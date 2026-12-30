#!/usr/bin/env bash
set -euo pipefail

eval "$(shellspec - -c) exit 1"

task_path="../deprecated-image-check.yaml"

if [[ ! -f "${task_path}" ]]; then
    echo "ERROR: Task file not found: ${task_path}"
    exit 1
fi

task_script="$(mktemp --tmpdir deprecated-image-check-script_XXXXXXXXXX.sh)"
catalog_retry="$(mktemp --tmpdir deprecated-image-check-catalog-retry_XXXXXXXXXX.sh)"
yq -r '.spec.steps[] | select(.name == "check-images").script' "${task_path}" > "${task_script}"
awk '
  /^# BEGIN CATALOG RETRY$/ { capture = 1; next }
  /^# END CATALOG RETRY$/ { capture = 0 }
  capture
' "${task_script}" > "${catalog_retry}"
# shellcheck source=/dev/null
. "${catalog_retry}"

cleanup() {
    rm -f "${task_script}" "${catalog_retry}"
}
trap cleanup EXIT

# curl is invoked inside a command substitution, so mock state must live in
# files to survive the subshell: $CATALOG_MOCK_STATE holds one HTTP code per
# line, consumed top-down; $SLEEP_MOCK_STATE records the backoff seconds used.
state_dir="$(mktemp --tmpdir deprecated-image-check-spec_XXXXXXXXXX -d)"
# mocks run in a sanitized subshell: only exported variables reach them
export CATALOG_MOCK_STATE="${state_dir}/catalog_responses"
export SLEEP_MOCK_STATE="${state_dir}/sleeps"
cleanup_state() {
    rm -rf "${state_dir}"
}
trap cleanup_state EXIT

setup_responses() {
    printf '%s\n' "$@" > "${CATALOG_MOCK_STATE}"
    : > "${SLEEP_MOCK_STATE}"
}

Describe "query_red_hat_catalog"
    outfile=""

    BeforeEach 'outfile="$(mktemp --tmpdir catalog-data_XXXXXXXXXX.json)"'

    AfterEach 'rm -f "${outfile}"'

    It "succeeds on the first attempt when the Catalog responds 200"
        setup_responses 200

        Mock curl
            outfile_arg=""
            while (( $# > 0 )); do
                case "$1" in
                    -o) outfile_arg="$2"; shift 2 ;;
                    *) shift ;;
                esac
            done
            code=$(head -n1 "${CATALOG_MOCK_STATE}")
            tail -n +2 "${CATALOG_MOCK_STATE}" > "${CATALOG_MOCK_STATE}.tmp" && mv "${CATALOG_MOCK_STATE}.tmp" "${CATALOG_MOCK_STATE}"
            printf '{"data": true}' > "${outfile_arg}"
            echo "${code}"
        End

        Mock sleep
            echo "$1" >> "${SLEEP_MOCK_STATE}"
        End

        When call query_red_hat_catalog "registry.access.redhat.com" "ubi10/nginx-126" "${outfile}"
        The output should eq "200"
        The status should be success
        The contents of file "${SLEEP_MOCK_STATE}" should equal ""
        The contents of file "${outfile}" should equal '{"data": true}'
    End

    It "recovers from a transient 503 and succeeds on retry"
        setup_responses 503 200

        Mock curl
            outfile_arg=""
            while (( $# > 0 )); do
                case "$1" in
                    -o) outfile_arg="$2"; shift 2 ;;
                    *) shift ;;
                esac
            done
            code=$(head -n1 "${CATALOG_MOCK_STATE}")
            tail -n +2 "${CATALOG_MOCK_STATE}" > "${CATALOG_MOCK_STATE}.tmp" && mv "${CATALOG_MOCK_STATE}.tmp" "${CATALOG_MOCK_STATE}"
            printf '{"data": true}' > "${outfile_arg}"
            echo "${code}"
        End

        Mock sleep
            echo "$1" >> "${SLEEP_MOCK_STATE}"
        End

        When call query_red_hat_catalog "registry.access.redhat.com" "ubi10/nginx-126" "${outfile}"
        The output should eq "200"
        The status should be success
        The contents of file "${SLEEP_MOCK_STATE}" should equal "5"
        The error should include "attempt 1/3. Retrying in 5s..."
    End

    It "retries a transient 429 and 503 with exponential backoff and succeeds"
        setup_responses 429 503 200

        Mock curl
            outfile_arg=""
            while (( $# > 0 )); do
                case "$1" in
                    -o) outfile_arg="$2"; shift 2 ;;
                    *) shift ;;
                esac
            done
            code=$(head -n1 "${CATALOG_MOCK_STATE}")
            tail -n +2 "${CATALOG_MOCK_STATE}" > "${CATALOG_MOCK_STATE}.tmp" && mv "${CATALOG_MOCK_STATE}.tmp" "${CATALOG_MOCK_STATE}"
            printf '{"data": true}' > "${outfile_arg}"
            echo "${code}"
        End

        Mock sleep
            echo "$1" >> "${SLEEP_MOCK_STATE}"
        End

        When call query_red_hat_catalog "registry.access.redhat.com" "ubi10/nginx-126" "${outfile}"
        The output should eq "200"
        The status should be success
        The contents of file "${SLEEP_MOCK_STATE}" should equal "5
10"
        The error should include "attempt 1/3. Retrying in 5s..."
        The error should include "attempt 2/3. Retrying in 10s..."
    End

    It "retries connection errors and gives up after 3 attempts"
        setup_responses 000 000 000

        Mock curl
            outfile_arg=""
            while (( $# > 0 )); do
                case "$1" in
                    -o) outfile_arg="$2"; shift 2 ;;
                    *) shift ;;
                esac
            done
            code=$(head -n1 "${CATALOG_MOCK_STATE}")
            tail -n +2 "${CATALOG_MOCK_STATE}" > "${CATALOG_MOCK_STATE}.tmp" && mv "${CATALOG_MOCK_STATE}.tmp" "${CATALOG_MOCK_STATE}"
            printf '{"data": true}' > "${outfile_arg}"
            echo "${code}"
        End

        Mock sleep
            echo "$1" >> "${SLEEP_MOCK_STATE}"
        End

        When call query_red_hat_catalog "registry.access.redhat.com" "ubi10/nginx-126" "${outfile}"
        The output should eq "000"
        The status should be failure
        The contents of file "${SLEEP_MOCK_STATE}" should equal "5
10"
        The error should include "after 3 attempts"
    End

    It "does not retry a 404 response"
        setup_responses 404

        Mock curl
            outfile_arg=""
            while (( $# > 0 )); do
                case "$1" in
                    -o) outfile_arg="$2"; shift 2 ;;
                    *) shift ;;
                esac
            done
            code=$(head -n1 "${CATALOG_MOCK_STATE}")
            tail -n +2 "${CATALOG_MOCK_STATE}" > "${CATALOG_MOCK_STATE}.tmp" && mv "${CATALOG_MOCK_STATE}.tmp" "${CATALOG_MOCK_STATE}"
            printf '{"data": true}' > "${outfile_arg}"
            echo "${code}"
        End

        Mock sleep
            echo "sleep should not be called" >> "${SLEEP_MOCK_STATE}"
        End

        When call query_red_hat_catalog "registry.access.redhat.com" "ubi10/nginx-126" "${outfile}"
        The output should eq "404"
        The status should be success
        The contents of file "${SLEEP_MOCK_STATE}" should equal ""
    End

    It "does not retry a permanent 403 response"
        setup_responses 403

        Mock curl
            outfile_arg=""
            while (( $# > 0 )); do
                case "$1" in
                    -o) outfile_arg="$2"; shift 2 ;;
                    *) shift ;;
                esac
            done
            code=$(head -n1 "${CATALOG_MOCK_STATE}")
            tail -n +2 "${CATALOG_MOCK_STATE}" > "${CATALOG_MOCK_STATE}.tmp" && mv "${CATALOG_MOCK_STATE}.tmp" "${CATALOG_MOCK_STATE}"
            printf '{"data": true}' > "${outfile_arg}"
            echo "${code}"
        End

        Mock sleep
            echo "sleep should not be called" >> "${SLEEP_MOCK_STATE}"
        End

        When call query_red_hat_catalog "registry.access.redhat.com" "ubi10/nginx-126" "${outfile}"
        The output should eq "403"
        The status should be success
        The contents of file "${SLEEP_MOCK_STATE}" should equal ""
    End
End
