![PhotoFramer: an example of a framed photo of a glass tower, with location, date and camera settings in the white bottom border](assets/images/github-social-preview.svg)


# PhotoFramer

PhotoFramer is a Bash shell script to add professional frames with EXIF metadata and geolocation to your photos.


## Table of Contents

- [Features](#features)
   * [Core Functionality](#core-functionality)
   * [Metadata Display](#metadata-display)
   * [Performance & Reliability](#performance--reliability)
   * [Safety Features](#safety-features)
- [Requirements](#requirements)
   * [System](#system)
      + [Install](#install)
   * [Internet Access](#internet-access)
   * [Font](#font)
   * [Avatar/Logo](#avatarlogo)
- [Installation](#installation)
- [Usage](#usage)
   * [Basic Usage](#basic-usage)
   * [What it does](#what-it-does)
   * [Output Format](#output-format)
- [Configuration](#configuration)
   * [Geocoding Settings](#geocoding-settings)
- [Examples](#examples)
   * [Framed images](#framed-images)
   * [Before framing](#before-framing)
   * [After framing](#after-framing)
- [Important Notes](#important-notes)
   * [Directory Safety](#directory-safety)
   * [Geocoding API](#geocoding-api)
   * [Image Formats](#image-formats)
- [Troubleshooting](#troubleshooting)
   * ["Input and output directories are the same"](#input-and-output-directories-are-the-same)
   * [No location found](#no-location-found)
   * [Missing EXIF data](#missing-exif-data)
   * [Font warnings](#font-warnings)
- [Logging](#logging)
- [Contributing](#contributing)
- [License](#license)
- [Credits](#credits)


## Features

### Core Functionality

- **Smart Framing**: Adds white frames with configurable padding (50px sides, 50px top, 200px bottom)
- **EXIF Extraction**: Reads and displays camera metadata including ISO, shutter speed, aperture, and focal length
- **GPS Geocoding**: Converts GPS coordinates to human-readable location names using OpenStreetMap's Nominatim API
- **Branding Support**: Adds custom logo/avatar to bottom frame (preserves original DPI for print quality)


### Metadata Display

- **Left Side**: Location + date + time (12-hour format with AM/PM)
- **Right Side**: Camera settings (ISO, exposure, aperture, focal length)
- **Date Handling**: Extracts DateTimeOriginal from EXIF, falls back to file modification date
- **Smart Formatting**: Converts decimal exposures to fractions (e.g., 0.004 → 1/250s)


### Performance & Reliability

- **Geocoding Cache**: Caches location lookups to avoid repeated API calls and respect rate limits
- **Progress Tracking**: Visual progress bar with ETA for batch processing
- **Comprehensive Logging**: Console output + detailed log file
- **Graceful Degradation**: Handles missing metadata without crashing


### Safety Features

- **Directory Protection**: Prevents accidental overwrite of original images (input/output must differ)
- **Dependency Checking**: Validates all required tools before processing
- **Case-Insensitive**: Supports .jpg, .jpeg, .JPG, .JPEG, .png, .PNG


## Requirements

### System

- Linux (bash 4.0+)
- ImageMagick (identify + convert)
- exiftool
- bc, curl, jq, coreutils (realpath)

#### Install

```bash
sudo apt install imagemagick exiftool bc curl jq coreutils
```


### Internet Access

- [Nominatim](https://nominatim.org/) API access (free, no API key)
- Valid email address required for API requests


### Font

- Inter font recommended: `Inter[wght].ttf`
- Falls back to system sans if not found


### Avatar/Logo

- PNG file with transparency (recommended)
- Any size (script resizes to 100×100px)


## Installation

1. **Clone or download** the script to your preferred location

2. **Make it executable**:
   ```bash
   chmod +x photoframer.sh
   ```

3. **Create a photo folder** outside of this repository, with an `edit/` folder in it:
   ```bash
   mkdir -p ~/Pictures/my-photos/edit
   ```

   | Folder      | Purpose                                                  |
   |-------------|----------------------------------------------------------|
   | `edit/`     | Put the photos you want to frame here                    |
   | `framed/`   | Framed photos are saved here (created automatically)     |
   | `unframed/` | Originals are moved here after a run (created automatically) |

   Keeping photos outside the repository means they can never be committed
   by accident, and `git clean` can't delete them.

4. **Add your settings** (optional): copy `photoframer.conf.example` to
   `photoframer.conf` in your photo folder and adjust it:
   ```bash
   cp photoframer.conf.example ~/Pictures/my-photos/photoframer.conf
   ```
   ```bash
   AVATAR="/path/to/your/logo.png"
   FONT="/path/to/Inter[wght].ttf"
   NOMINATIM_EMAIL="your-email@example.com"
   ```
   Any setting from the top of `photoframer.sh` can be overridden there, so
   the script itself never contains personal data. The avatar is optional:
   if `AVATAR` doesn't exist, photos are framed without it.


## Usage

Run the script from your photo folder, or pass the folder as argument:

```bash
cd ~/Pictures/my-photos && /path/to/photoframer/photoframer.sh
# or
/path/to/photoframer/photoframer.sh ~/Pictures/my-photos
```


### Basic Usage

Put the photos you want to frame into `edit/` and run the script. It frames them into `framed/` and moves the originals to `unframed/`.


### What it does

1. Scans `INPUT_DIR` for supported images
1. Extracts EXIF metadata and GPS coordinates
1. Reverse-geocodes coordinates to location names
1. Creates framed photo in `OUTPUT_DIR`
1. Moves the originals from `INPUT_DIR` to `UNFRAMED_DIR` at the end
   (a file that already exists in `UNFRAMED_DIR` is left in place with a warning)


### Output Format

**Top frame**: 50px white border  
**Left frame**: 50px white border  
**Right frame**: 50px white border  
**Bottom frame**: 200px with:

- Left: `City, Country  ·  YYYY-MM-DD  ·  HH:MM AM/PM`
- Right: `ISO 100  1/250s  f/8  50mm`
- Avatar/logo aligned left


## Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `FRAME_PADDING` | `50` | Left/right padding in pixels |
| `TOP_FRAME_HEIGHT` | `50` | Top frame height in pixels |
| `BOTTOM_FRAME_HEIGHT` | `200` | Bottom frame height in pixels |
| `FONT_SIZE` | `26` | Text size in points |
| `TEXT_COLOR` | `#000000` | Text color (hex) |
| `FRAME_COLOR` | `white` | Frame background color |
| `AVATAR_SIZE` | `100` | Avatar size in pixels |
| `SHOW_PROGRESS_BAR` | `true` | Show/hide progress indicator |
| `SHOW_COORDINATES_AS_FALLBACK` | `false` | Show coordinates if no location name |


### Geocoding Settings

| Variable | Description |
|----------|-------------|
| `NOMINATIM_EMAIL` | **Required** - Your email (respects API policy) |
| `NOMINATIM_ACCEPT_LANGUAGE` | Language for location names (default: "en") |
| `CACHE_FILE` | Cache file location (avoid repeated API calls) |


## Examples

### Framed images

You can find many examples of images framed with PhotoFramer here:

- [Pixelfed: @j15k](https://pixelfed.social/j15k)
- [Mastodon: @j15k](https://mastodon.social/@j15k)
- [Bluesky: @j15k.com](https://bsky.app/profile/j15k.com)


### Before framing

```
photo.jpg (4096 × 3072 pixels)
```

### After framing

```
photo.jpg (4096 × 3072 pixels)
- 50px top white bar
- 50px left/right padding
- 200px bottom bar with metadata
- Avatar and text overlays
```


## Important Notes

### Directory Safety

- **Input and output directories must be different**
- Script checks this automatically to prevent overwriting originals


### Geocoding API

- Uses Nominatim (OpenStreetMap) - free, no API key required
- **Must provide valid email** in `NOMINATIM_EMAIL`
- 1-second delay between requests (respects API limits)
- Results cached to avoid redundant lookups


### Image Formats

- Supports: JPG, JPEG, PNG (case-insensitive)
- Preserves original quality (no recompression)
- Maintains original DPI for print


## Troubleshooting

### "No edit/ folder found"

Run the script from your photo folder, or pass the folder as argument:
`photoframer.sh /path/to/photos`. The folder must contain `edit/`.


### "Photo folder is inside the PhotoFramer repository"

The script refuses to work on photos inside its own repository, so they
can't be published by accident. Move them to a separate folder.


### "Input, output and unframed directories must be different"

If you override `INPUT_DIR`, `OUTPUT_DIR` or `UNFRAMED_DIR` in
`photoframer.conf`, use three different directories.


### No location found

- Check if photo has GPS coordinates: `exiftool -gpslatitude photo.jpg`
- Verify internet connection
- Set `SHOW_COORDINATES_AS_FALLBACK="true"` to show coordinates instead


### Missing EXIF data

Script handles missing values gracefully:
- Missing ISO → `--`
- Missing location → shows date/time only
- Missing GPS → skips location lookup


### Font warnings

- Install Inter font or update `FONT` path
- Script falls back to system sans font automatically


## Logging

- Console output shows progress and current file
- Full log saved to `$INPUT_DIR/log.txt`
- Geocoding cache saved to `$INPUT_DIR/geocode_cache.txt`


## Contributing

Report issues or suggest features via [GitHub Issues](https://github.com/j15k/photoframer/issues).


## License

MIT License - Free for personal and commercial use.


## Credits

- Reverse geocoding: [Nominatim](https://nominatim.org/) (OpenStreetMap)
- Image processing: [ImageMagick](https://imagemagick.org/)
- Metadata: [ExifTool](https://exiftool.org/) by Phil Harvey
