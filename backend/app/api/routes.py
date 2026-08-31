import logging

from fastapi import APIRouter, HTTPException, Request

from app.core.config import settings
from app.models.schemas import GenerateRequest, JobCreated, JobProgress, JobStatus
from app.services.generation import job_store

logger = logging.getLogger("learnlock")
router = APIRouter()


@router.get("/health")
async def health() -> dict:
    return {"status": "ok"}


@router.post("/v1/questions/generate", status_code=202)
async def generate(req: GenerateRequest, request: Request) -> JobCreated:
    count = max(settings.min_batch_size, min(req.count, settings.max_batch_size))
    topic_str = ", ".join(f"{t.name}({t.difficulty})" for t in req.topics)
    logger.info(f"POST /v1/questions/generate from {request.client.host} — count={count}, topics=[{topic_str}]")
    job = job_store.create(count)
    job_store.launch(job, req.topics)
    logger.info(f"  → job {job.job_id} created (requested={count}, status={job.status})")
    return JobCreated(job_id=job.job_id, status=job.status)


@router.get("/v1/jobs/{job_id}")
async def job_status(job_id: str, request: Request) -> JobStatus:
    job = job_store.get(job_id)
    if job is None:
        logger.warning(f"GET /v1/jobs/{job_id} from {request.client.host} — 404 not found")
        raise HTTPException(status_code=404, detail="job not found")
    status = JobStatus(
        job_id=job.job_id,
        status=job.status,
        progress=JobProgress(validated=job.validated, requested=job.requested),
        questions=job.questions if job.status == "done" else None,
        error=job.error,
    )
    if job.status == "done":
        logger.info(f"GET /v1/jobs/{job_id} — done ({job.validated}/{job.requested} validated, {len(job.questions or [])} returned)")
    elif job.status == "failed":
        logger.error(f"GET /v1/jobs/{job_id} — failed: {job.error}")
    else:
        logger.info(f"GET /v1/jobs/{job_id} — {job.status} ({job.validated}/{job.requested})")
    return status
