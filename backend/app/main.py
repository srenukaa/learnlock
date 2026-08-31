import logging

from fastapi import FastAPI, Request
import time

from app.api.routes import router

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
logger = logging.getLogger("learnlock")

app = FastAPI(title="LearnLock API", version="0.1.0")
app.include_router(router)

@app.middleware("http")
async def log_requests(request: Request, call_next):
    start = time.time()
    response = await call_next(request)
    duration = (time.time() - start) * 1000
    logger.info(
        f"{request.client.host}:{request.client.port} - \"{request.method} {request.url.path} HTTP/{request.scope.get('http_version', '1.1')}\" "
        f"{response.status_code} [{duration:.1f}ms]"
    )
    return response

@app.on_event("startup")
async def log_startup():
    logger.info("LearnLock API started — ready for question generation")
