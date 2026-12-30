# Changelog

<!-- Format guidelines: https://keepachangelog.com/en/1.1.0/#how -->

## 0.5.2

### Added

- Retry transient Red Hat Catalog failures (connection errors, HTTP 429, HTTP 5xx) up to 3 attempts with exponential backoff. HTTP 404 and other 4xx responses are not retried (STONEINTG-1970).

## 0.5.1

### Fixed

- Drop `limits.cpu` on `check-images` for KONFLUX-14352 / KONFLUX-14370 policy compliance (`requests.cpu` unchanged).

## 0.5

### Added

- Added support for SPDX SBOMs.

## 0.4

### Added

- Added mandatory `IMAGE_URL` and `IMAGE_DIGEST` parameters.

### Removed

- Removed unused `PYXIS_HTTP_CODE` result.

## 0.3

### Changed

- Removed workspace requirement (no PVC needed).

## 0.2

### Changed

- Changed workspace name from `sanity-ws` to `test-ws`.

## 0.1

### Added

- Initial version of the `deprecated-image-check` task.
