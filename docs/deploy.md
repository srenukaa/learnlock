# Deploy — Backend to Cloud Run

The backend is a FastAPI service in `backend/`. It runs anywhere that can host a Python container; the documented path for "on Firebase" is **Cloud Run** (Firebase Hosting can proxy to it, because Firebase Cloud Functions is Node-first).

## Local run

```powershell
cd backend
python -m venv .venv; .\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
$env:AI_API_KEY="sk-..."; $env:AI_BASE_URL="https://api.openai.com/v1"; $env:AI_MODEL="gpt-4o-mini"
uvicorn app.main:app --reload --port 8080
# http://localhost:8080/health
# http://localhost:8080/docs  (OpenAPI)
```

## Cloud Run deploy

```powershell
# One-time: set project + enable APIs
gcloud config set project YOUR_PROJECT_ID
gcloud services enable run.googleapis.com artifactregistry.googleapis.com

# Deploy from source (Cloud Build builds the Dockerfile)
gcloud run deploy learnlock-api `
  --source backend `
  --region us-central1 `
  --allow-unauthenticated `
  --set-env-vars AI_MODEL=gpt-4o-mini `
  --set-secrets AI_API_KEY=learnlock-openai-key:latest

# Optional: map Firebase Hosting -> Cloud Run
# firebase.json: { "hosting": { "rewrites": [{ "source": "/api/**", "run": { "serviceId": "learnlock-api", "region": "us-central1" } }] } }
# firebase deploy --only hosting
```

Secrets via Secret Manager is preferred for `AI_API_KEY` (never commit keys, never bundle them into the Flutter app). The service scales to zero when idle; first-refill cold starts are acceptable because the job+poll hides latency. Timeouts up to 60m are available on Cloud Run but the job API already avoids long blocking requests.
