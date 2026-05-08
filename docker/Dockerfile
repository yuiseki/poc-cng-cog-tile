# Build image for cog-tile Knative ksvc.
#
# rio-tiler reads COG tiles on demand via GDAL vsicurl or local path.
# No local data mount is required when COG_PATH is a /vsicurl/ URL.

FROM python:3.12-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libgdal-dev \
        gdal-bin \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY functions/cog-tile/requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY functions/cog-tile/src/ ./src/

ENV HOST=0.0.0.0 \
    PORT=8080 \
    COG_PATH=/data/sample.tif \
    TILE_FORMAT=PNG \
    TILE_SIZE=512

EXPOSE 8080

CMD ["uvicorn", "src.main:app", "--host", "0.0.0.0", "--port", "8080"]
