# Changelog

All notable changes to PhotoFramer will be documented here.


## [2.0.0] - 2026-12-23

This release changes how the script is called and configured. Existing
setups need to be migrated, see "Changed".


### Changed

- **Breaking:** The script works on a photo folder outside of the
  repository: `photoframer.sh [PHOTO_DIR]` (default: current directory).
  It frames `PHOTO_DIR/edit` into `PHOTO_DIR/framed` instead of using
  hardcoded input and output paths.
- **Breaking:** Personal settings (avatar, font, email) go into
  `PHOTO_DIR/photoframer.conf` instead of the script, see
  `photoframer.conf.example`.
- **Breaking:** `FONT_SIZE` is now the text height in pixels (default 42.6)
  and no longer depends on the avatar's DPI.
- Log and geocoding cache are written to `edit/`.
- Default avatar and font paths use `$HOME`.
- New header and GitHub social preview images, icon (SVG).


### Added

- Originals are moved from `edit/` to `unframed/` at the end of a run.
  Files that already exist in `unframed/` are left in place with a warning.
- Frame, avatar and text scale with the photo width, relative to
  `REFERENCE_WIDTH` (4096 px), so 8192 px photos get the same proportions.
- `--help` option and `VERSION`, also used in the Nominatim User-Agent.
- Safety checks: refuses to work on a photo folder inside the repository
  or without an `edit/` folder.


### Fixed

- The script stopped silently when the avatar file was missing. Photos
  are now framed without the avatar.
- Text was too small and too low with avatars that have 72 DPI.


### Removed

- Hardcoded `INPUT_DIR` and `OUTPUT_DIR` in the script.


## [1.0.0] - 2026-03-15


### Added

- Initial release
- Image framing with configurable padding and frame heights
- EXIF metadata extraction for:
  - Date and time (DateTimeOriginal)
  - ISO sensitivity (multiple tag fallbacks)
  - Shutter speed (preserves fraction format)
  - Aperture (F-number)
  - Focal length
- GPS coordinate extraction and reverse geocoding via Nominatim
- Location caching to reduce API calls
- Avatar/logo overlay with DPI preservation
- Progress bar with ETA for batch processing
- Comprehensive logging (console + file)
- Dependency validation for all required tools
- Directory safety check (prevents overwriting originals)
- Support for case-insensitive file extensions (.jpg, .jpeg, .JPG, .JPEG, .png, .PNG)
- 12-hour time format with AM/PM
- Graceful handling of missing metadata (displays "--")
- Fallback to system sans font if Inter not found


### Technical

- Written in pure bash with set -euo pipefail for robustness
- Uses bc for floating-point calculations
- Implements Nominatim API best practices (User-Agent, From headers, rate limiting)
- Maintains original image DPI for print quality


### Known Issues

- No resume capability for interrupted batch processing
- Does not handle rotated images automatically
- Single font for all text elements
