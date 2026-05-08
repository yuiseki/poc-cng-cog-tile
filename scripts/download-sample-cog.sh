#!/usr/bin/env bash
# Download the Abidjan COG sample used in UNopenGIS/7 Issue #893
# Title: Maxar 2019 Abidjan Mosaic
# Source: OpenAerialMap
# License: CC BY-NC 4.0
# Resolution: 30cm, RGB 8-bit

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="$SCRIPT_DIR/../data"
DEST="$DATA_DIR/abidjan.tif"
URL="https://oin-hotosm-temp.s3.amazonaws.com/5ea338e5c70abb0005869e8e/0/5ea338e5c70abb0005869e8f.tif"

mkdir -p "$DATA_DIR"

if [ -f "$DEST" ]; then
  echo "Already downloaded: $DEST"
  echo "Size: $(du -sh "$DEST" | cut -f1)"
  exit 0
fi

echo "Downloading Abidjan Mosaic (~1.8GB)..."
echo "URL: $URL"
curl -L -o "$DEST" "$URL"
echo "Done: $DEST ($(du -sh "$DEST" | cut -f1))"

echo ""
echo "Checking with gdalinfo..."
gdalinfo "$DEST" | head -20
