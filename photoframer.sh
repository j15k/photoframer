#!/bin/bash

set -euo pipefail

VERSION="2.0.0"

# PhotoFramer: adds a white frame to photos, showing location, date, camera
# settings and an optional avatar

# Usage: photoframer.sh [PHOTO_DIR]
# PHOTO_DIR defaults to the current directory and must contain an edit/ folder.
# Keep PHOTO_DIR outside of this repository so photos are never published.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ $# -gt 1 ] || [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
    echo "PhotoFramer $VERSION"
    echo "Usage: $(basename "$0") [PHOTO_DIR]"
    echo "Frames the photos in PHOTO_DIR/edit (default: current directory)."
    exit 0
fi
PHOTO_DIR="$(realpath "${1:-$PWD}")"
INPUT_DIR="$PHOTO_DIR/edit"          # Photos waiting to be framed
OUTPUT_DIR="$PHOTO_DIR/framed"       # Framed photos are saved here
UNFRAMED_DIR="$PHOTO_DIR/unframed"   # Originals are moved here after framing
SUPPORTED_EXTENSIONS=("jpg" "jpeg" "JPG" "JPEG" "png" "PNG")
AVATAR="$HOME/Pictures/avatars/avatar.png"  # Optional, skipped if missing
FONT="$HOME/.local/share/fonts/font.ttf"
FONT_SIZE=42.6  # Text height in pixels (independent of avatar DPI)
TEXT_COLOR="#000000"
FRAME_COLOR="white"
FRAME_PADDING=50
BOTTOM_FRAME_HEIGHT=200
TOP_FRAME_HEIGHT=50
AVATAR_SIZE=100
# Frame, avatar and text sizes above are for photos about REFERENCE_WIDTH wide.
# Wider photos get them multiplied by a whole number (8192 px -> x2), so all
# framed photos have the same proportions.
REFERENCE_WIDTH=4096

# Nominatim API configuration
NOMINATIM_EMAIL="your-email@example.com"  # Replace with your email
NOMINATIM_USER_AGENT="PhotoFramer/$VERSION"
SHOW_COORDINATES_AS_FALLBACK="false"
NOMINATIM_ACCEPT_LANGUAGE="en"  # Request English results from Nominatim

# Progress bar configuration
SHOW_PROGRESS_BAR="true"  # Set to "false" to disable progress bar

# Personal settings: put overrides such as AVATAR="/path/to/logo.png" into
# PHOTO_DIR/photoframer.conf (see photoframer.conf.example)
LOCAL_CONFIG="$PHOTO_DIR/photoframer.conf"
if [ -f "$LOCAL_CONFIG" ]; then
    # shellcheck source=/dev/null
    source "$LOCAL_CONFIG"
fi

LOG_FILE="$INPUT_DIR/log.txt"
CACHE_FILE="$INPUT_DIR/geocode_cache.txt"

# Bottom frame layout (sizes at REFERENCE_WIDTH, scaled for wider photos):
# the 100 px avatar sits 50 px above the bottom edge, so its center is
# 100 px from the bottom, the middle of the 200 px bottom frame
AVATAR_OFFSET_FROM_BOTTOM=50

# Text baseline: tuned so text at FONT_SIZE 42.6 is vertically centered on the avatar
TEXT_BASELINE_FROM_BOTTOM=$((AVATAR_OFFSET_FROM_BOTTOM + 20))

# Right side text: ISO, exposure, aperture and focal length
RIGHT_TEXT_FROM_BOTTOM=$TEXT_BASELINE_FROM_BOTTOM

# Left side text: location, date and time
LEFT_TEXT_FROM_BOTTOM=$TEXT_BASELINE_FROM_BOTTOM

# VALIDATE DEPENDENCIES
# ============================================================================
echo "Checking dependencies..."

# Check realpath
if ! command -v realpath &> /dev/null; then
    echo "ERROR: realpath not found."
    echo "Please install: sudo apt install coreutils -y"
    exit 1
fi

# Check ImageMagick
if ! command -v identify &> /dev/null || ! command -v convert &> /dev/null; then
    echo "ERROR: ImageMagick (identify/convert) not found."
    echo "Please install: sudo apt install imagemagick -y"
    exit 1
fi

# Check exiftool
if ! command -v exiftool &> /dev/null; then
    echo "ERROR: exiftool not found."
    echo "Please install: sudo apt install exiftool -y"
    exit 1
fi

# Check bc
if ! command -v bc &> /dev/null; then
    echo "ERROR: bc not found."
    echo "Please install: sudo apt install bc -y"
    exit 1
fi

# Check curl
if ! command -v curl &> /dev/null; then
    echo "ERROR: curl not found."
    echo "Please install: sudo apt install curl -y"
    exit 1
fi

# Check jq
if ! command -v jq &> /dev/null; then
    echo "ERROR: jq not found."
    echo "Please install: sudo apt install jq -y"
    exit 1
fi

# Check if font exists
if [ ! -f "$FONT" ]; then
    echo "WARNING: Font not found at: $FONT"
    echo "Falling back to system sans font"
    FONT="Sans"
fi

# Check if avatar exists
if [ ! -f "$AVATAR" ]; then
    echo "WARNING: Avatar file not found at: $AVATAR"
    echo "Framing photos without avatar"
    AVATAR=""
fi

echo "All dependencies satisfied."
echo ""

# ============================================================================
# DIRECTORY SAFETY CHECK
# ============================================================================

# Never write photos into this repository
case "$(realpath -m "$INPUT_DIR")/" in
    "$SCRIPT_DIR"/*)
        echo "ERROR: Photo folder is inside the PhotoFramer repository: $PHOTO_DIR" >&2
        echo "Keep your photos in a separate folder and run: $(basename "$0") /path/to/photos" >&2
        exit 1
        ;;
esac

if [ ! -d "$INPUT_DIR" ]; then
    echo "ERROR: No edit/ folder found in: $PHOTO_DIR" >&2
    echo "Run the script from your photo folder or pass it as argument: $(basename "$0") /path/to/photos" >&2
    exit 1
fi

mkdir -p "$OUTPUT_DIR" "$UNFRAMED_DIR"

# Input, output and unframed directories must all be different
if [ "$(realpath "$INPUT_DIR")" = "$(realpath "$OUTPUT_DIR")" ] ||
   [ "$(realpath "$INPUT_DIR")" = "$(realpath "$UNFRAMED_DIR")" ] ||
   [ "$(realpath "$OUTPUT_DIR")" = "$(realpath "$UNFRAMED_DIR")" ]; then
    echo "ERROR: Input, output and unframed directories must be different!" >&2
    echo "This would overwrite your original images. Please use different directories." >&2
    exit 1
fi

# ============================================================================
# FUNCTIONS
# ============================================================================

# Function to log messages to both console and file
log() {
    echo "$1" | tee -a "$LOG_FILE"
}

# Function for debug messages - sends to stderr so they won't be captured
debug() {
    echo "$1" >&2
    echo "$1" >> "$LOG_FILE"
}

# Function to display progress bar
show_progress() {
    local current=$1
    local total=$2
    local start_time=$3
    
    if [ "$SHOW_PROGRESS_BAR" != "true" ]; then
        return
    fi
    
    local percent=$((current * 100 / total))
    local filled=$((percent / 2))
    local empty=$((50 - filled))
    
    # Calculate ETA
    local current_time
    current_time=$(date +%s)
    local elapsed=$((current_time - start_time))
    local eta=0
    
    if [ "$current" -gt 0 ]; then
        # Use integer arithmetic to avoid floating point issues
        # Multiply by 100 to preserve precision
        local avg_time_ms=$((elapsed * 100 / current))
        local remaining=$((total - current))
        eta=$((avg_time_ms * remaining / 100))
    fi
    
    # Format ETA as mm:ss
    local eta_min=$((eta / 60))
    local eta_sec=$((eta % 60))
    local eta_formatted
    eta_formatted=$(printf "%02d:%02d" "$eta_min" "$eta_sec")
    
    # Build progress bar
    printf "\rProgress: ["
    for ((i=0; i<filled; i++)); do printf "#"; done
    for ((i=0; i<empty; i++)); do printf " "; done
    printf "] %3d%% (%d/%d) ETA: %s" "$percent" "$current" "$total" "$eta_formatted"
}

# Function to convert DMS to decimal degrees
dms_to_decimal() {
    local dms="$1"
    local direction="$2"
    local decimal=0
    
    if [[ "$dms" =~ ([0-9.]+)[^0-9]*([0-9.]+)[^0-9]*([0-9.]+)? ]]; then
        local degrees="${BASH_REMATCH[1]}"
        local minutes="${BASH_REMATCH[2]}"
        local seconds="${BASH_REMATCH[3]:-0}"
        
        decimal=$(echo "scale=8; $degrees + $minutes/60 + $seconds/3600" | bc)
        
        if [[ "$direction" == "S" ]] || [[ "$direction" == "W" ]]; then
            decimal=$(echo "scale=8; -$decimal" | bc)
        fi
    fi
    
    echo "$decimal"
}

# Function to get location from coordinates - ONLY returns the location string
get_location() {
    local lat="$1"
    local lon="$2"
    local cache_key="${lat},${lon}"
    local location=""
    
    # Check cache first
    if [ -f "$CACHE_FILE" ]; then
        location=$(grep "^${cache_key}|" "$CACHE_FILE" | cut -d'|' -f2)
        if [ -n "$location" ] && [ "$location" != "null" ] && [ "$location" != "__NOLOCATION__" ]; then
            echo "$location"
            return 0
        fi
    fi
    
    # Debug output goes to stderr, not stdout
    debug "    Looking up location for: $lat, $lon"
    
    # Call Nominatim API with English language preference
    local response
    response=$(curl -s "https://nominatim.openstreetmap.org/reverse?lat=${lat}&lon=${lon}&format=json&zoom=18&addressdetails=1&accept-language=${NOMINATIM_ACCEPT_LANGUAGE}" \
        -H "User-Agent: ${NOMINATIM_USER_AGENT}" \
        -H "From: ${NOMINATIM_EMAIL}" 2>/dev/null)
    
    # Parse the response to get English location names
    if [ -n "$response" ] && [ "$response" != "[]" ] && [ "$response" != "{}" ]; then
        # Try to get English names first, then fall back to local names
        local city
        city=$(echo "$response" | jq -r '.address.city // .address.town // .address.village // .address.suburb // .address.hamlet // .address.municipality // ""')
        
        local country
        country=$(echo "$response" | jq -r '.address.country // ""')
        
        local state
        state=$(echo "$response" | jq -r '.address.state // .address.region // ""')
        
        # Construct location string in English
        if [ -n "$city" ] && [ -n "$country" ]; then
            location="${city}, ${country}"
        elif [ -n "$city" ]; then
            location="$city"
        elif [ -n "$state" ] && [ -n "$country" ]; then
            location="${state}, ${country}"
        elif [ -n "$country" ]; then
            location="$country"
        else
            # Last resort: use display name but try to get English version
            location=$(echo "$response" | jq -r '.display_name // ""' | cut -d',' -f1-2 | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        fi
        
        # Clean up location
        location=$(echo "$location" | sed 's/^"//g' | sed 's/"$//g' | xargs)
    fi
    
    # Cache the result
    if [ -n "$location" ]; then
        echo "${cache_key}|${location}" >> "$CACHE_FILE"
        echo "$location"
    else
        echo "${cache_key}|__NOLOCATION__" >> "$CACHE_FILE"
        echo ""
    fi
    
    # Rate limiting
    sleep 1
}

# ============================================================================
# PHOTOFRAMER MAIN SCRIPT
# ============================================================================

# Create empty log and cache files
: > "$LOG_FILE"
: > "$CACHE_FILE"

# Get avatar DPI for print quality preservation
log "Checking avatar DPI..."
AVATAR_DPI=""
if [ -n "$AVATAR" ]; then
    AVATAR_DPI=$(identify -format "%x" "$AVATAR" 2>/dev/null | head -1 | cut -d' ' -f1 | sed 's/[^0-9.]//g' || true)
fi
if [ -z "$AVATAR_DPI" ] || [ "$AVATAR_DPI" = "0" ] || [ "$AVATAR_DPI" = "." ]; then
    AVATAR_DPI=300  # Default to 300 if not detected
    log "  Avatar DPI not detected, using default: ${AVATAR_DPI} DPI"
else
    log "  Avatar DPI detected: ${AVATAR_DPI} DPI"
fi

# Count total files to process
log "Scanning for files..."
total_files=0
for img in "$INPUT_DIR"/*; do
    if [ -f "$img" ]; then
        ext="${img##*.}"
        ext_lower=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
        extensions_lower=$(printf "%s\n" "${SUPPORTED_EXTENSIONS[@]}" | tr '[:upper:]' '[:lower:]' | tr '\n' '|')
        extensions_lower="${extensions_lower%|}"
        if [[ "$extensions_lower" == *"$ext_lower"* ]]; then
            total_files=$((total_files + 1))
        fi
    fi
done

log "=== PhotoFramer $VERSION Started ==="
log "Input directory: $INPUT_DIR"
log "Output directory: $OUTPUT_DIR"
log "Unframed directory: $UNFRAMED_DIR"
log "Supported extensions: ${SUPPORTED_EXTENSIONS[*]}"
log "Total files to process: $total_files"
log "Log file: $LOG_FILE"
log "Geocoding cache: $CACHE_FILE"
log "Avatar DPI: $AVATAR_DPI"
log ""

if [ $total_files -eq 0 ]; then
    log "No matching files found. Exiting."
    exit 0
fi

# Create lowercase version for case-insensitive matching
extensions_lower=$(printf "%s\n" "${SUPPORTED_EXTENSIONS[@]}" | tr '[:upper:]' '[:lower:]' | tr '\n' '|')
extensions_lower="${extensions_lower%|}"  # Remove trailing pipe

# Initialize progress tracking
current_file=0
start_time=$(date +%s)
processed_files=()  # Originals that were framed successfully

for img in "$INPUT_DIR"/*; do
    if [ -f "$img" ]; then
        # Check extension case-insensitively
        ext="${img##*.}"
        ext_lower=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
        
        if [[ "$extensions_lower" == *"$ext_lower"* ]]; then
            current_file=$((current_file + 1))
            filename=$(basename "$img")
            
            # Show progress before processing each file
            if [ "$SHOW_PROGRESS_BAR" = "true" ]; then
                show_progress "$current_file" "$total_files" "$start_time"
                echo ""  # New line after progress bar
            fi
            
            log "Processing: $filename ($current_file/$total_files)"
            
            # Get image dimensions
            dimensions=$(identify -format "%w %h" "$img")
            width=$(echo "$dimensions" | cut -d' ' -f1)
            height=$(echo "$dimensions" | cut -d' ' -f2)
            
            # Scale frame, avatar and text by a whole number relative to REFERENCE_WIDTH
            scale=$(( (width + REFERENCE_WIDTH / 2) / REFERENCE_WIDTH ))
            [ "$scale" -lt 1 ] && scale=1
            pad=$((FRAME_PADDING * scale))
            top_frame=$((TOP_FRAME_HEIGHT * scale))
            bottom_frame=$((BOTTOM_FRAME_HEIGHT * scale))
            avatar_size=$((AVATAR_SIZE * scale))
            avatar_offset=$((AVATAR_OFFSET_FROM_BOTTOM * scale))
            left_text_offset=$((LEFT_TEXT_FROM_BOTTOM * scale))
            right_text_offset=$((RIGHT_TEXT_FROM_BOTTOM * scale))
            font_size=$(echo "$FONT_SIZE * $scale" | bc)
            [ "$scale" -gt 1 ] && log "  Scaling frame x${scale} for ${width}px wide photo"

            # Calculate new dimensions for framed image
            # Add frame on all sides: top, bottom, left, right
            new_width=$((width + 2 * pad))
            new_height=$((height + top_frame + bottom_frame))
            
            # Get metadata
            datetime=$(identify -format "%[EXIF:DateTimeOriginal]" "$img" 2>/dev/null)
            if [ -z "$datetime" ]; then
                datetime=$(date -r "$img" +"%Y:%m:%d %H:%M:%S")
            fi

            # Parse date and time
            date_part=$(echo "$datetime" | cut -d' ' -f1 | tr ':' '-')
            time_part=$(echo "$datetime" | cut -d' ' -f2)

            # ================================================================
            # TIME FORMATTING - 12-hour clock, handles leading zeros safely
            # ================================================================
            # Parse time components safely by stripping leading zeros
            hour=$(echo "$time_part" | cut -d':' -f1 | sed 's/^0*//')
            minute=$(echo "$time_part" | cut -d':' -f2 | sed 's/^0*//')

            # Handle empty values (e.g., if stripping zeros removed everything)
            [ -z "$hour" ] && hour=0
            [ -z "$minute" ] && minute=0

            # Convert to 12-hour format with AM/PM
            if [ "$hour" -ge 12 ]; then
                if [ "$hour" -eq 12 ]; then
                    display_hour=12
                else
                    display_hour=$((hour - 12))
                fi
                ampm="PM"
            else
                if [ "$hour" -eq 0 ]; then
                    display_hour=12
                else
                    display_hour=$hour
                fi
                ampm="AM"
            fi

            # Format with leading zero for minute (printf with %02d handles this safely)
            time_formatted=$(printf "%d:%02d %s" "$display_hour" "$minute" "$ampm")
            datetime_combined="${date_part}  ·  ${time_formatted}"
            # ================================================================
            
            # Get GPS coordinates
            log "  Extracting GPS coordinates..."
            
            gps_lat_raw=$(exiftool -GPSLatitude -s3 "$img" 2>/dev/null | head -1)
            gps_lon_raw=$(exiftool -GPSLongitude -s3 "$img" 2>/dev/null | head -1)
            gps_lat_ref=$(exiftool -GPSLatitudeRef -s3 "$img" 2>/dev/null | head -1)
            gps_lon_ref=$(exiftool -GPSLongitudeRef -s3 "$img" 2>/dev/null | head -1)
            
            location=""
            
            if [ -n "$gps_lat_raw" ] && [ -n "$gps_lon_raw" ] && 
               [ "$gps_lat_raw" != "null" ] && [ "$gps_lon_raw" != "null" ] &&
               [ "$gps_lat_raw" != "-" ] && [ "$gps_lon_raw" != "-" ]; then
                
                log "    GPS coordinates found: $gps_lat_raw, $gps_lon_raw"
                
                if [[ "$gps_lat_raw" == *"deg"* ]]; then
                    lat_decimal=$(dms_to_decimal "$gps_lat_raw" "${gps_lat_ref:-N}")
                    lon_decimal=$(dms_to_decimal "$gps_lon_raw" "${gps_lon_ref:-E}")
                else
                    lat_decimal="$gps_lat_raw"
                    lon_decimal="$gps_lon_raw"
                fi
                
                log "    Decimal coordinates: $lat_decimal, $lon_decimal"
                
                if [ -n "$lat_decimal" ] && [ -n "$lon_decimal" ] && 
                   [ "$lat_decimal" != "0" ] && [ "$lon_decimal" != "0" ]; then
                    
                    location_result=$(get_location "$lat_decimal" "$lon_decimal")
                    
                    if [ -n "$location_result" ]; then
                        location="$location_result"
                        log "    Location found: $location"
                    else
                        if [ "$SHOW_COORDINATES_AS_FALLBACK" = "true" ]; then
                            coordinates_display=$(printf "%.4f, %.4f" "$lat_decimal" "$lon_decimal")
                            location="$coordinates_display"
                            log "    Using coordinates as fallback: $location"
                        else
                            location=""
                            log "    No location found"
                        fi
                    fi
                fi
            else
                log "    No GPS coordinates found"
            fi
            
            # Get EXIF data - FOCAL LENGTH
            focal=$(identify -format "%[EXIF:FocalLength]" "$img" 2>/dev/null | sed 's/[^0-9\/]//g')
            if [ -n "$focal" ] && [ "$focal" != "null" ]; then
                if [[ "$focal" == *"/"* ]]; then
                    num=$(echo "$focal" | cut -d'/' -f1)
                    den=$(echo "$focal" | cut -d'/' -f2)
                    if [ -n "$den" ] && [ "$den" -ne 0 ] 2>/dev/null; then
                        focal=$(echo "scale=1; $num/$den" | bc)
                    else
                        focal="$num"
                    fi
                fi
                focal="${focal}mm"
            else
                focal="--"
            fi
            
            # Get EXIF data - APERTURE
            aperture=$(identify -format "%[EXIF:FNumber]" "$img" 2>/dev/null)
            if [ -n "$aperture" ] && [ "$aperture" != "null" ]; then
                if [[ "$aperture" == *"/"* ]]; then
                    num=$(echo "$aperture" | cut -d'/' -f1)
                    den=$(echo "$aperture" | cut -d'/' -f2)
                    if [ -n "$den" ] && [ "$den" -ne 0 ] 2>/dev/null; then
                        aperture=$(echo "scale=1; $num/$den" | bc)
                    else
                        aperture="$num"
                    fi
                fi
                aperture="f/$aperture"
            else
                aperture="--"
            fi
            
            # Get EXIF data - EXPOSURE (using exiftool to preserve fraction format)
            exposure=$(exiftool -ExposureTime -s3 "$img" 2>/dev/null | head -1)
            if [ -n "$exposure" ] && [ "$exposure" != "null" ] && [ "$exposure" != "-" ]; then
                # exiftool often returns fractions like "1/20"
                if [[ "$exposure" == *"/"* ]]; then
                    exposure="${exposure}s"
                else
                    # If it's a decimal, try to convert to fraction
                    exposure_decimal="$exposure"
                    if (( $(echo "$exposure_decimal < 1" | bc -l) )); then
                        denominator=$(echo "scale=0; 1 / $exposure_decimal + 0.5" | bc)
                        exposure="1/${denominator}s"
                    else
                        exposure="${exposure_decimal}s"
                    fi
                fi
            else
                exposure="--"
            fi
            
            # Get EXIF data - ISO (MULTIPLE METHODS)
            iso="--"
            
            # Method 1: Direct EXIF tag with identify
            iso_raw=$(identify -format "%[EXIF:ISOSpeedRatings]" "$img" 2>/dev/null | xargs)
            if [ -n "$iso_raw" ] && [ "$iso_raw" != "null" ] && [ "$iso_raw" != "-" ]; then
                iso_clean="${iso_raw//[^0-9]/}"
                if [ -n "$iso_clean" ]; then
                    iso="ISO $iso_clean"
                    log "    ISO found via identify: $iso"
                fi
            fi
            
            # Method 2: Try ISO tag with identify
            if [ "$iso" = "--" ]; then
                iso_raw=$(identify -format "%[EXIF:ISO]" "$img" 2>/dev/null | xargs)
                if [ -n "$iso_raw" ] && [ "$iso_raw" != "null" ] && [ "$iso_raw" != "-" ]; then
                    iso_clean="${iso_raw//[^0-9]/}"
                    if [ -n "$iso_clean" ]; then
                        iso="ISO $iso_clean"
                        log "    ISO found via identify ISO tag: $iso"
                    fi
                fi
            fi
            
            # Method 3: Try exiftool
            if [ "$iso" = "--" ]; then
                for tag in "ISO" "ISOSpeed" "ISOSpeedRatings" "BaseISO" "RecommendedExposureIndex"; do
                    iso_raw=$(exiftool -$tag -s3 "$img" 2>/dev/null | head -1 | xargs)
                    if [ -n "$iso_raw" ] && [ "$iso_raw" != "null" ] && [ "$iso_raw" != "-" ]; then
                        iso_clean="${iso_raw//[^0-9]/}"
                        if [ -n "$iso_clean" ]; then
                            iso="ISO $iso_clean"
                            log "    ISO found via exiftool ($tag): $iso"
                            break
                        fi
                    fi
                done
            fi
            
            # Method 4: Try exiftool's EXIF:ISO tag as last resort
            if [ "$iso" = "--" ]; then
                iso_raw=$(exiftool -EXIF:ISO -s3 "$img" 2>/dev/null | head -1 | xargs)
                if [ -n "$iso_raw" ] && [ "$iso_raw" != "null" ] && [ "$iso_raw" != "-" ]; then
                    iso_clean="${iso_raw//[^0-9]/}"
                    if [ -n "$iso_clean" ]; then
                        iso="ISO $iso_clean"
                        log "    ISO found via exiftool EXIF:ISO: $iso"
                    fi
                fi
            fi
            
            # Construct left side text (location + date/time)
            if [ -n "$location" ]; then
                left_text="${location}  ·  ${datetime_combined}"
            else
                left_text="${datetime_combined}"
            fi
            
            # Construct right side text (ISO, exposure, aperture, focal length)
            right_text="${iso}        ${exposure}        ${aperture}        ${focal}"
            
            log "  Debug - Final values:"
            log "    Left text: $left_text"
            log "    Right text: $right_text"
            
            # Create framed image with metadata
            # First, create canvas, then composite the image on top
            # Avatar is resized to fit avatar_size x avatar_size (keeping its aspect
            # ratio) and keeps its DPI. Text is drawn at 72 DPI so that font_size is
            # in pixels, independent of the avatar's DPI.
            avatar_args=()
            left_text_x=$pad
            if [ -n "$AVATAR" ]; then
                avatar_args=(
                    \( "$AVATAR" -resize ${avatar_size}x${avatar_size} -density "${AVATAR_DPI}" -units PixelsPerInch -background none \)
                    -gravity southwest
                    -geometry +${pad}+${avatar_offset}
                    -composite
                )
                left_text_x=$(( (FRAME_PADDING + AVATAR_SIZE + FRAME_PADDING - 4) * scale ))
            fi
            convert -size "${new_width}x${new_height}" xc:"$FRAME_COLOR" \
                "$img" -geometry +${pad}+${top_frame} -composite \
                -font "$FONT" \
                -pointsize "$font_size" \
                "${avatar_args[@]}" \
                -density 72 -units PixelsPerInch \
                -gravity southwest \
                -fill "$TEXT_COLOR" \
                -annotate +${left_text_x}+${left_text_offset} "$left_text" \
                -gravity southeast \
                -fill "$TEXT_COLOR" \
                -annotate +${pad}+${right_text_offset} "$right_text" \
                "$OUTPUT_DIR/$filename" >> "$LOG_FILE" 2>&1
            
            log "  Saved to: $OUTPUT_DIR/$filename"
            log ""
            processed_files+=("$img")
        fi
    fi
done

# Print final newline and summary
if [ "$SHOW_PROGRESS_BAR" = "true" ]; then
    echo ""  # Final newline after progress bar
fi

# Move originals of framed photos from INPUT_DIR to UNFRAMED_DIR
log "Moving originals to: $UNFRAMED_DIR"
moved_files=0
for img in "${processed_files[@]}"; do
    filename=$(basename "$img")
    if [ -e "$UNFRAMED_DIR/$filename" ]; then
        log "  WARNING: $filename already exists in $UNFRAMED_DIR, original left in $INPUT_DIR"
        continue
    fi
    mv -n "$img" "$UNFRAMED_DIR/"
    moved_files=$((moved_files + 1))
done
log "Moved $moved_files of ${#processed_files[@]} originals"
log ""

# Calculate total time
end_time=$(date +%s)
total_time=$((end_time - start_time))
total_min=$((total_time / 60))
total_sec=$((total_time % 60))

log "=== PhotoFramer Script Completed ==="
log "Processed $total_files files in ${total_min}m ${total_sec}s"
log "Complete log saved to: $LOG_FILE"

exit 0
