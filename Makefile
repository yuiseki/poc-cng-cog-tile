.PHONY: download build up down verify clean

# Download sample COG (Abidjan, ~1.8GB)
download:
	bash scripts/download-sample-cog.sh

# Build Docker image
build:
	docker compose build

# Start service
up:
	docker compose up

up-detach:
	docker compose up -d

# Stop service
down:
	docker compose down

# Verify tiles are served
verify:
	bash scripts/verify.sh

# Quick curl checks
check-meta:
	curl -s http://localhost:8080/metadata | python3 -m json.tool

check-tilejson:
	curl -s http://localhost:8080/tilejson.json | python3 -m json.tool

# Save a sample tile
save-tile:
	@mkdir -p /tmp/cog-tiles
	curl -so /tmp/cog-tiles/test.png "http://localhost:8080/tiles/13/3822/3984.png" && \
	  echo "Saved to /tmp/cog-tiles/test.png ($(wc -c < /tmp/cog-tiles/test.png) bytes)"

clean:
	docker compose down --rmi local
	rm -rf data/abidjan.tif
