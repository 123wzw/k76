from fastapi import FastAPI, HTTPException, BackgroundTasks, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from typing import Optional, Dict, Any, List
import logging
import time
import asyncio
from concurrent.futures import ThreadPoolExecutor, TimeoutError as FuturesTimeoutError
import os

from osm_processor import OSMProcessor
from style_processor import StyleProcessor, STYLE_CONFIGS

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

app = FastAPI(title="City Generator API", version="3.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    max_age=3600,
)

processor = OSMProcessor()
style_processor = StyleProcessor()
executor = ThreadPoolExecutor(max_workers=2)

REQUEST_TIMEOUT = 45
MAX_RADIUS_LIMIT = 1500

VALID_STYLES = list(STYLE_CONFIGS.keys())


class CityRequest(BaseModel):
    lat: float = Field(..., ge=-90.0, le=90.0, description="Latitude in degrees")
    lon: float = Field(..., ge=-180.0, le=180.0, description="Longitude in degrees")
    radius: Optional[int] = Field(500, ge=100, le=MAX_RADIUS_LIMIT, description="Radius in meters (100-1500)")
    style: Optional[str] = Field("modern", description="Visual style: modern, cyberpunk, medieval, steampunk, ancient, sci_fi")
    seed: Optional[int] = Field(None, description="Random seed for deterministic style generation")


class StyleInfo(BaseModel):
    id: str
    name: str
    description: str


class HealthResponse(BaseModel):
    status: str
    message: str
    timestamp: float


class CityResponse(BaseModel):
    success: bool
    data: Optional[Dict[str, Any]] = None
    error: Optional[str] = None
    processing_time: float = 0.0
    from_cache: bool = False


@app.get("/health", response_model=HealthResponse)
async def health_check():
    return HealthResponse(
        status="ok", 
        message="City Generator API v3 is running",
        timestamp=time.time()
    )


@app.get("/api/styles", response_model=List[StyleInfo])
async def get_available_styles():
    return style_processor.get_available_styles()


@app.get("/api/styles/{style_id}", response_model=Dict[str, Any])
async def get_style_config(style_id: str):
    if style_id not in STYLE_CONFIGS:
        raise HTTPException(status_code=404, detail=f"Style '{style_id}' not found")
    return style_processor.get_style_config(style_id)


@app.get("/api/city", response_model=CityResponse)
async def get_city(
    lat: float = Query(..., ge=-90.0, le=90.0),
    lon: float = Query(..., ge=-180.0, le=180.0),
    radius: int = Query(500, ge=100, le=MAX_RADIUS_LIMIT),
    style: str = Query("modern", description="Visual style"),
    seed: Optional[int] = Query(None, description="Random seed")
):
    return await _process_request(lat, lon, radius, style, seed)


@app.post("/api/generate-city", response_model=CityResponse)
async def generate_city(request: CityRequest):
    return await _process_request(request.lat, request.lon, request.radius, request.style, request.seed)


async def _process_request(lat: float, lon: float, radius: int, style: str = "modern", seed: Optional[int] = None) -> CityResponse:
    start_time = time.time()
    
    if style not in VALID_STYLES:
        logger.warning(f"Unknown style '{style}', falling back to 'modern'")
        style = "modern"
    
    if radius > MAX_RADIUS_LIMIT:
        radius = MAX_RADIUS_LIMIT
        logger.warning(f"Radius clamped to {MAX_RADIUS_LIMIT}m")
    
    cache_key = OSMProcessor._get_cache_key(lat, lon, radius)
    style_cache_key = f"{cache_key}_{style}_{seed}"
    
    styled_cached = OSMProcessor._get_cached(style_cache_key)
    if styled_cached:
        return CityResponse(
            success=True,
            data=styled_cached,
            processing_time=round(time.time() - start_time, 2),
            from_cache=True
        )
    
    base_cached = OSMProcessor._get_cached(cache_key)
    if base_cached:
        logger.info(f"Base data cached, applying style '{style}'")
        styled_data = style_processor.apply_style_to_city(
            base_cached.copy(), style, seed
        )
        OSMProcessor._set_cache(style_cache_key, styled_data)
        return CityResponse(
            success=True,
            data=styled_data,
            processing_time=round(time.time() - start_time, 2),
            from_cache=True
        )
    
    try:
        loop = asyncio.get_event_loop()
        result = await asyncio.wait_for(
            loop.run_in_executor(
                executor,
                processor.get_city_data,
                lat, lon, radius, REQUEST_TIMEOUT
            ),
            timeout=REQUEST_TIMEOUT + 5
        )
        
        OSMProcessor._set_cache(cache_key, result)
        
        styled_result = style_processor.apply_style_to_city(result, style, seed)
        
        OSMProcessor._set_cache(style_cache_key, styled_result)
        
        return CityResponse(
            success=True,
            data=styled_result,
            processing_time=round(time.time() - start_time, 2),
            from_cache=False
        )
        
    except asyncio.TimeoutError:
        logger.error(f"Request timed out after {REQUEST_TIMEOUT}s for lat={lat}, lon={lon}")
        raise HTTPException(
            status_code=408,
            detail=f"Request timed out. Try reducing the radius (current: {radius}m, max: {MAX_RADIUS_LIMIT}m)"
        )
    except TimeoutError as e:
        logger.error(f"Processing timeout: {e}")
        raise HTTPException(
            status_code=408,
            detail=f"Processing timed out. Try reducing the radius or choosing a less dense area."
        )
    except Exception as e:
        logger.error(f"Error processing request: {str(e)}", exc_info=True)
        raise HTTPException(
            status_code=500,
            detail=f"Internal server error: {str(e)[:200]}"
        )


@app.exception_handler(HTTPException)
async def http_exception_handler(request, exc):
    return JSONResponse(
        status_code=exc.status_code,
        content={
            "success": False,
            "error": exc.detail,
            "processing_time": 0
        }
    )


@app.on_event("shutdown")
async def shutdown_event():
    logger.info("Shutting down executor...")
    executor.shutdown(wait=False)


if __name__ == "__main__":
    import uvicorn
    port = int(os.environ.get("PORT", "8000"))
    uvicorn.run(app, host="0.0.0.0", port=port, timeout_keep_alive=60)
