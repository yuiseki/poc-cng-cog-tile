#!/usr/bin/env bash
# Verify cog-tile function is serving tiles correctly
# Run this while docker-compose up (or Knative) is running

set -euo pipefail

HOST="${COG_TILE_HOST:-localhost}"
PORT="${COG_TILE_PORT:-8080}"
BASE="http://$HOST:$PORT"

echo "=== cog-tile verification ==="
echo "Target: $BASE"
echo ""

echo "--- GET / ---"
curl -sf "$BASE/" | python3 -m json.tool
echo ""

echo "--- GET /healthz ---"
curl -sf "$BASE/healthz" | python3 -m json.tool
echo ""

echo "--- GET /metadata ---"
curl -sf "$BASE/metadata" | python3 -m json.tool
echo ""

echo "--- GET /tilejson.json ---"
curl -sf "$BASE/tilejson.json" | python3 -m json.tool
echo ""

# Abidjan centroid: ~lon=-3.98, lat=5.35 -> z14 tile: 7644/7968 approx
# Get tile coordinates from metadata bounds first
echo "--- GET /tiles/13/3822/3984.png (Abidjan area, z13) ---"
TILE_FILE="/tmp/cog-tile-test.png"
HTTP_CODE=$(curl -sf -o "$TILE_FILE" -w "%{http_code}" "$BASE/tiles/13/3822/3984.png" || true)
echo "HTTP status: $HTTP_CODE"
if [ "$HTTP_CODE" = "200" ]; then
  echo "Tile size: $(wc -c < "$TILE_FILE") bytes"
  echo "SUCCESS: tile served"
else
  echo "Tile may be outside bounds - check /metadata for valid zoom/bounds"
fi
echo ""

echo "=== verification complete ==="
