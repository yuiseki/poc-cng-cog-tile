# poc-cng-cog-tile

**Mission: If we have FaaS, do we need Martin?**

This PoC serves XYZ raster tiles directly from Cloud-Optimized GeoTIFF (COG)
as a Knative function, without Martin.

## Motivation

[UNopenGIS/7 Issue #893](https://github.com/UNopenGIS/7/issues/893) investigates
Martin's experimental COG support. The key finding:

- Martin's `unstable-cog` feature requires a strictly structured COG:
  `TILING_SCHEME=GoogleMapsCompatible`, specific IFD layout, etc.
- An arbitrary COG (e.g. directly from OpenAerialMap) needs a multi-step
  `gdalwarp` + `gdal_translate` pipeline to become Martin-compatible.

**This PoC tests a different question:** can a FaaS function serve tiles from
any COG directly, without the preprocessing that Martin requires?

If yes, then for edge / sovereign deployments (Raspberry Pi, small node),
a FaaS function replaces Martin with no special data preparation.

## Approach

```
COG (any projection, any structure)
        |
        v
cog-tile (FastAPI + rio-tiler, Knative)
        |
        v
GET /tiles/{z}/{x}/{y}.png   (XYZ raster tiles)
GET /tilejson.json
GET /metadata
```

[rio-tiler](https://cogeotiff.github.io/rio-tiler/) handles on-the-fly
reprojection and window reads. No preprocessing required.

## Comparison with Martin approach

| | Martin experimental COG | cog-tile FaaS |
|---|---|---|
| COG requirements | GoogleMapsCompatible, specific IFD | any valid COG |
| Preprocessing | gdalwarp + gdal_translate (multi-step) | none |
| Scale to zero | no (separate process) | yes (Knative) |
| Deployment | binary + config file | container + Knative |
| Tile endpoint | `/{source}/{z}/{x}/{y}` | `/tiles/{z}/{x}/{y}.{fmt}` |

## Sample data

Uses the same data as Issue #893:

- Title: `Maxar 2019 Abidjan Mosaic`
- Source: OpenAerialMap
- URL: `https://oin-hotosm-temp.s3.amazonaws.com/5ea338e5c70abb0005869e8e/0/5ea338e5c70abb0005869e8f.tif`
- Size: ~1.8 GB
- Resolution: 30 cm, RGB 8-bit
- Projection: EPSG:32630 (WGS 84 / UTM zone 30N)
- License: CC BY-NC 4.0

Note: this COG does **not** meet Martin's GoogleMapsCompatible requirements.
rio-tiler handles it directly.

## Quick start (Docker Compose)

```bash
# 1. Download sample COG (~1.8GB)
make download

# 2. Build and start
make build
make up-detach

# 3. Verify
make verify
```

Tile endpoint: `http://localhost:8080/tiles/{z}/{x}/{y}.png`

## Endpoints

| Path | Description |
|---|---|
| `GET /` | Service info |
| `GET /healthz` | Health check |
| `GET /metadata` | COG metadata (bounds, zoom range, CRS, bands) |
| `GET /tilejson.json` | TileJSON 2.2.0 |
| `GET /tiles/{z}/{x}/{y}.png` | PNG tile |
| `GET /tiles/{z}/{x}/{y}.webp` | WebP tile |

## Configuration

| Env var | Default | Description |
|---|---|---|
| `COG_PATH` | `/data/sample.tif` | Path to COG file (local or `/vsicurl/https://...`) |
| `TILE_FORMAT` | `PNG` | Default tile format (`PNG`, `WEBP`, `JPEG`) |
| `TILE_SIZE` | `512` | Tile size in pixels |

Remote COG via GDAL vsicurl:

```yaml
environment:
  COG_PATH: /vsicurl/https://oin-hotosm-temp.s3.amazonaws.com/5ea338e5c70abb0005869e8e/0/5ea338e5c70abb0005869e8f.tif
```

## Knative deployment (Raspberry Pi)

See [poc-cng-function-node](../poc-cng-function-node) for cluster setup.

```bash
# Build and push to local registry
docker build -t NODE_IP:5000/cog-tile:latest ./functions/cog-tile
docker push NODE_IP:5000/cog-tile:latest

# Deploy
sed "s/NODE_IP/YOUR_NODE_IP/g" manifests/knative/cog-tile.yaml | kubectl apply -f -
```

## Repository structure

```
.
├── README.md
├── Makefile
├── docker-compose.yml
├── .gitignore
├── data/                        COG files (git-ignored, .gitkeep only)
├── functions/
│   └── cog-tile/
│       ├── Dockerfile
│       ├── requirements.txt
│       └── src/
│           └── main.py          FastAPI + rio-tiler tile server
├── manifests/
│   └── knative/
│       └── cog-tile.yaml        Knative Service definition
└── scripts/
    ├── download-sample-cog.sh   Download Abidjan sample
    └── verify.sh                Smoke test against running service
```

## Relationship to poc-cng-function-node

`poc-cng-function-node` demonstrated that:
- DuckDB-based vector tile generation works on a Raspberry Pi
- FaaS (Knative) can replace specialized tile servers for vector data

`poc-cng-cog-tile` extends this to raster tiles:
- rio-tiler-based raster tile generation from COG
- FaaS (Knative) as a replacement for Martin's COG serve mode

Together they suggest that a small CNG function node can serve both
vector and raster tiles without Martin or other dedicated tile servers.
