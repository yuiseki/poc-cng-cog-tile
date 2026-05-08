"""
cog-tile: COG XYZ tile server as a Knative function

Mission: If we have FaaS, do we need Martin?
Martin's experimental COG support requires a strictly structured
GoogleMapsCompatible COG. This function serves XYZ tiles directly
from any valid COG using rio-tiler, with no special preprocessing.
"""

import os
import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
import rasterio
from rio_tiler.io import COGReader
from rio_tiler.errors import TileOutsideBounds
from rasterio.warp import transform_bounds

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

COG_PATH = os.environ.get("COG_PATH", "/data/sample.tif")
TILE_FORMAT = os.environ.get("TILE_FORMAT", "PNG")  # PNG or WEBP
TILE_SIZE = int(os.environ.get("TILE_SIZE", "512"))


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("cog-tile starting up")
    logger.info("COG_PATH: %s", COG_PATH)
    logger.info("TILE_FORMAT: %s", TILE_FORMAT)
    logger.info("TILE_SIZE: %s", TILE_SIZE)

    # Validate COG is readable on startup
    try:
        with COGReader(COG_PATH) as cog:
            logger.info("COG info: bounds=%s minzoom=%s maxzoom=%s",
                        cog.bounds, cog.minzoom, cog.maxzoom)
    except Exception as e:
        logger.warning("COG validation warning: %s", e)

    yield
    logger.info("cog-tile shutting down")


app = FastAPI(lifespan=lifespan)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET"],
    allow_headers=["*"],
)

MEDIA_TYPES = {
    "PNG": "image/png",
    "WEBP": "image/webp",
    "JPEG": "image/jpeg",
}


@app.get("/")
def root():
    return {"service": "cog-tile", "cog": COG_PATH}


@app.get("/healthz")
def healthz():
    return {"status": "ok"}


@app.get("/metadata")
def metadata():
    try:
        with COGReader(COG_PATH) as cog:
            info = cog.info()
            return {
                "cog": COG_PATH,
                "bounds": list(cog.bounds) if isinstance(cog.bounds, (list, tuple)) else [cog.bounds.left, cog.bounds.bottom, cog.bounds.right, cog.bounds.top],
                "crs": str(info.crs),
                "minzoom": cog.minzoom,
                "maxzoom": cog.maxzoom,
                "dtype": info.dtype,
                "nodata_type": info.nodata_type,
                "colorinterp": info.colorinterp,
                "band_descriptions": info.band_descriptions,
            }
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/tilejson.json")
def tilejson(request: Request):
    try:
        # Derive base URL from the incoming request so tiles URLs work
        # correctly whether accessed via localhost, Knative, or Cloudflare.
        base_url = str(request.base_url).rstrip("/")
        # TileJSON requires WGS84 bounds. Open with rasterio directly to get
        # the native CRS and convert to EPSG:4326 via transform_bounds.
        with rasterio.open(COG_PATH) as ds:
            src_bounds = ds.bounds  # BoundingBox namedtuple (.left/.bottom/.right/.top)
            left, bottom, right, top = transform_bounds(
                ds.crs, "EPSG:4326",
                src_bounds.left, src_bounds.bottom, src_bounds.right, src_bounds.top
            )
        wgs84_bounds = [left, bottom, right, top]
        center_lon = (left + right) / 2
        center_lat = (bottom + top) / 2
        with COGReader(COG_PATH) as cog:
            return JSONResponse({
                "tilejson": "2.2.0",
                "name": os.path.basename(COG_PATH),
                "description": "COG tile served by cog-tile FaaS",
                "version": "1.0.0",
                "attribution": "",
                "scheme": "xyz",
                "tiles": [
                    f"{base_url}/tiles/{{z}}/{{x}}/{{y}}.{TILE_FORMAT.lower()}"
                ],
                "minzoom": cog.minzoom,
                "maxzoom": cog.maxzoom,
                "bounds": wgs84_bounds,
                "center": [center_lon, center_lat, cog.minzoom],
                "format": TILE_FORMAT.lower(),
                "tileSize": TILE_SIZE,
            })
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/tiles/{z}/{x}/{y}.{fmt}")
def get_tile(z: int, x: int, y: int, fmt: str = "png"):
    fmt_upper = fmt.upper()
    media_type = MEDIA_TYPES.get(fmt_upper, "image/png")

    try:
        with COGReader(COG_PATH) as cog:
            img = cog.tile(x, y, z, tilesize=TILE_SIZE)
            data = img.render(img_format=fmt_upper)
            return Response(
                content=data,
                media_type=media_type,
                headers={
                    "Cache-Control": "public, max-age=86400",
                    "X-Tile": f"{z}/{x}/{y}",
                    "X-COG": os.path.basename(COG_PATH),
                },
            )
    except TileOutsideBounds:
        raise HTTPException(status_code=404, detail=f"Tile {z}/{x}/{y} is outside COG bounds")
    except Exception as e:
        logger.error("Tile error %s/%s/%s: %s", z, x, y, e)
        raise HTTPException(status_code=500, detail=str(e))
