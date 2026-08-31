# LearnLock — Implementation Plan

Detailed build plan for the LearnLock app. Requirements live in `../learnlock.txt`; repo-wide agent rules live in `../AGENTS.md`. This document is the execution roadmap: phases, contracts, data models, and acceptance criteria.

---

## 0. Locked-in architecture decisions

| # | Decision | Choice | Rationale |
|---|----------|--------|-----------|
| D1 | Lock-screen rendering | Dedicated native `LockActivity` (FlutterActivity with initial route `/lock`) started by the monitor service | Holding `SYSTEM_ALERT_WINDOW` exempts background activity launches (verified: Android BAL exception list), so the service can always bring the lock up. A Flutter-rendered overlay window is complex; not needed for MVP |
| D2 | Enforcement state owner | **Kotlin side** owns locked-package set + unlock expiries in native `SharedPreferences`; Dart pushes updates via MethodChannel and mirrors to SQLite for analytics/UI only | The service must decide lock/no-lock without waking Dart. One enforcement store, no cross-engine DB reads |
| D3 | Question selection on lock | Random unused question across all selected topics (apps are not mapped to topics) | Spec defines topics globally, no per-app topic mapping exists |
| D4 | Backend generation model | Async job: `POST /generate` → `{job_id}` → poll `GET /jobs/{id}` | 25–50 AI generations take minutes; blocking HTTP risks gateway/Cloud Run timeouts and client death during onboarding |
| D5 | Structured output contract | OpenAI-compatible `response_format: {"type":"json_schema","json_schema":{schema, name, strict:true}}` requesting an **array** of questions per call (~10/call) | Provider-swappable per spec; batching 25–50 questions into a handful of API calls keeps cost/latency sane |
| D6 | Local refill trigger | In-process check after every answer + re-check on LearnLock resume; WorkManager job as retry backstop for silent refills | Spec requires silent refill at 10–15 remaining and count re-check on app open (Android delays background work) |
| D7 | State management / stack | Riverpod + go_router + sqflite + dio | Minimal, mainstream, testable; sqflite avoids codegen moving parts for MVP (drift is the upgrade path if queries get complex) |

---

## 1. Target repository layout

```
learnlock/
├── AGENTS.md
├── learnlock.txt                  # product spec (source of truth)
├── docs/
│   └── implementation-plan.md     # this file
├── app/                           # Flutter (Android-only)
│   ├── lib/
│   │   ├── main.dart
│   │   └── src/
│   │       ├── core/              # theme, router, constants, db (SQLite), settings store
│   │   │   ├── native/            # MethodChannel bridge (typed Dart API over one channel)
│   │   │   └── features/
│   │   │       ├── onboarding/    # intro → topics → difficulty → apps → timer → permissions
│   │   │       ├── home/          # analytics dashboard + bottom nav
│   │   │       ├── apps/          # app selection + timer screens
│   │   │       ├── settings/
│   │   │       ├── lock/          # MCQ lock screen (route /lock, correct/wrong/emergency flows)
│   │   │       └── questions/     # repository, refill service, fallback seed loader
│   │   ├── assets/fallback_questions.json
│   │   └── android/app/src/main/kotlin/com/learnlock/app/
│   │       ├── MainActivity.kt
│   │       ├── LockActivity.kt
│   │       ├── MonitorService.kt        # foreground service (specialUse)
│   │       ├── NativeBridge.kt          # MethodChannel handler
│   │       └── usage/ForegroundDetector.kt
│   └── test/ ...
└── backend/
    ├── app/
    │   ├── main.py
    │   ├── core/config.py           # env-only secrets
    │   ├── api/routes.py            # /v1/questions/generate, /v1/jobs/{id}, /health
    │   ├── models/schemas.py        # pydantic Question/Job models (shared shape w/ app)
    │   └── services/
    │       ├── ai_provider.py       # OpenAI-compatible client wrapper
    │       ├── generation.py        # job worker, batched calls
    │       └── validation.py        # reject malformed/duplicate questions
    ├── tests/
    ├── Dockerfile
    └── requirements.txt
```

---

## 2. Data contracts

### 2.1 SQLite schema (app)

```sql
CREATE TABLE topics (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  difficulty TEXT NOT NULL CHECK (difficulty IN ('beginner','intermediate','advanced'))
);

CREATE TABLE selected_apps (
  package_name TEXT PRIMARY KEY,
  app_name TEXT NOT NULL,
  is_locked INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE questions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  topic TEXT NOT NULL,
  difficulty TEXT NOT NULL CHECK (difficulty IN ('beginner','intermediate','advanced')),
  question TEXT NOT NULL,
  choices_json TEXT NOT NULL,        -- JSON array of strings (3–5 items)
  correct_index INTEGER NOT NULL,    -- index into choices_json
  explanation TEXT NOT NULL,
  used INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL        -- epoch ms
);
CREATE INDEX idx_questions_usable ON questions(used, topic, difficulty);

CREATE TABLE answers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  question_id INTEGER NOT NULL REFERENCES questions(id),
  topic TEXT NOT NULL,
  was_correct INTEGER NOT NULL,
  attempt_no INTEGER NOT NULL,       -- 1 or 2 within one lock session
  answered_at INTEGER NOT NULL
);

CREATE TABLE emergency_unlocks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  granted_at INTEGER NOT NULL,
  duration_minutes INTEGER NOT NULL DEFAULT 5
);

CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
-- keys: theme ('system'|'dark'|'light'), unlock_seconds, onboarded ('1')
```

Seeding: on first run, copy `assets/fallback_questions.json` (~10 hand-written questions) into `questions` so locking works before any backend contact and when offline forever.

### 2.2 Backend REST API

All responses use the shared question shape. No auth (MVP).

```
POST /v1/questions/generate
  body: { "topics": [{"name":"history","difficulty":"beginner"}, ...],
          "count": 30 }                       // clamp server-side to [10, 50]
  202 -> { "job_id": "uuid", "status": "pending" }

GET /v1/jobs/{job_id}
  -> { "job_id": "...", "status": "pending"|"running"|"done"|"failed",
       "progress": { "validated": 18, "requested": 30 },      // while running/pending
       "questions": [Question...] }                            // when done (only valid ones)

GET /health -> 200 {}
```

`Question` = `{topic, difficulty, question, choices[3..5], correct_answer_index, explanation}`.
Server-side clamps: unknown topics → still generate (generic); count out of range → clamp; duplicate-choice/missing-field questions dropped by validation before ever entering `questions[]`.

### 2.3 Platform channel — `com.learnlock/native` (MethodChannel)

Dart → Kotlin (all return via `result`):

| Method | Args | Returns |
|---|---|---|
| `getInstalledApps` | – | `[{packageName, label}]` (launchable user apps; exclude self & system UI) |
| `hasUsageAccess` | – | `bool` (`AppOpsManager.unsafeCheckOpNoThrow`) |
| `openUsageAccessSettings` | – | – (`ACTION_USAGE_ACCESS_SETTINGS`) |
| `canDrawOverlays` | – | `bool` (`Settings.canDrawOverlays`) |
| `openOverlaySettings` | – | – (`ACTION_MANAGE_OVERLAY_PERMISSION` w/ package URI) |
| `isIgnoringBatteryOptimizations` | – | `bool` |
| `requestIgnoreBatteryOptimizations` | – | – (`ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`) |
| `startMonitoring` | `{lockedPackages:[String]}` | – (starts/stops FGS as needed) |
| `setLockedPackages` | `{lockedPackages:[String]}` | – (live update of running service) |
| `grantUnlock` | `{packageName, durationMs}` | – (writes expiry into native prefs; service honors it) |
| `isUnlocked` | `{packageName}` | `bool` (expiry > now) |
| `goHome` | – | – (launch `ACTION_MAIN/CATEGORY_HOME`) |

Kotlin → Dart: none required for MVP (LockActivity starts its own Flutter route). If later needed (e.g., permission-revoked warning while app open), add an EventChannel `com.learnlock/events`.

**Lock trigger flow:** `MonitorService` poll loop detects blocked pkg with expired/absent unlock → dedup guard (same pkg within 1s, `@Volatile lockVisible`) → `startActivity(LockActivity, NEW_TASK\|CLEAR_TOP\|SINGLE_TOP)` with `putExtra("package", pkg)` → LockActivity uses cached FlutterEngine, initial route `/lock?package=...`. Legal from background because SAW is granted (D1).

---

## 3. Phases

Each phase ends with explicit acceptance criteria. Order matters: contracts (P1/P3) unblock parallel work on UI and Kotlin.

### P0 — Scaffold (½ day)
- [ ] `flutter create app` (org `com.learnlock`, Android-only: strip ios/web/windows/macos/linux dirs), `minSdk = 26` (TYPE_APPLICATION_OVERLAY floor), target latest stable API.
- [ ] `backend/`: FastAPI + uvicorn + pydantic v2 + openai SDK; `pytest` wired.
- [ ] Add deps: riverpod, go_router, sqflite (+sqflite_common_ffi for tests), dio, shared_preferences, workmanager.
- [ ] Empty `/health` endpoint deploys to Cloud Run (proves deploy path early).
- **Done when**: `flutter run` shows counter page on device; `uvicorn` serves `/health`; CI-less local scripts documented in AGENTS.md.

### P1 — Backend: generation + validation (2–3 days)
- [ ] Pydantic `Question` schema mirroring §2.2 exactly (single source for response schema).
- [ ] `ai_provider.py`: thin client over any OpenAI-compatible endpoint; base URL/model/key from env (`AI_API_KEY`, `AI_BASE_URL`, `AI_MODEL`). Keys never leave backend.
- [ ] Structured-output call: json_schema strict mode, array-of-questions, ~10 per call, system prompt pins style (unambiguous single correct answer, plausible distractors, 1–2 sentence explanation).
- [ ] `validation.py`: drop questions failing — ≥3 choices, all choices distinct & non-empty, `correct_index` in range, non-empty explanation/topic; also near-duplicate text check within batch. Log rejects (count + reason codes).
- [ ] Job store: in-memory dict + asyncio task (MVP; swap to Redis/Cloud Tasks only if scaling demands). `POST /generate` clamps count, spawns worker, returns 202 immediately.
- [ ] Tests: validator unit tests (every rejection rule), generate-endpoint happy path with mocked provider, clamp behavior.
- **Done when**: `pytest` green; manual curl of generate→poll returns N valid questions; invalid ones demonstrably filtered.

### P2 — Flutter core + SQLite layer (2 days)
- [ ] DB helper (open/migrate/seed fallback questions), typed repositories: `QuestionsRepo` (fetch usable count, random unused pick, mark used), `AnalyticsRepo` (insert answer/emergency, stats aggregates), `SettingsStore`.
- [ ] Theme controller (system/dark/light) reading `settings`.
- [ ] Router skeleton with routes: `/onboarding/*`, `/home`, `/apps`, `/settings`, `/lock`.
- **Done when**: repository unit tests pass against in-memory sqlite (`sqflite_common_ffi`); theme switching works.

### P3 — Native Kotlin layer (3–4 days, parallelizable with P2 after contracts frozen)
- [ ] Implement full MethodChannel table (§2.3) incl. installed-apps listing honoring Android 11+ `<queries>` package visibility (declare `QUERY_ALL_PACKAGES` intent or filter by launch intent).
- [ ] `MonitorService`: FGS `specialUse` + `PROPERTY_SPECIAL_USE_FGS_SUBTYPE`, `START_STICKY`, persistent notification; poll loop ~900ms; `ForegroundDetector` implementing the rolling-window event query (keep last-known pkg in field, backdate on startup).
- [ ] Enforcement state: native SharedPreferences {locked set, unlocks map}; check = locked && !unlocked.
- [ ] `LockActivity`: translucent-over-blocked-app launch with dedup guard + flags; reads `package` extra; hosts cached FlutterEngine at `/lock` route. Handle "engine busy" edge (app already open → just navigate main app to `/lock` via channel callback instead).
- [ ] `goHome`, battery-optimization intent, overlay-settings intents verified on device.
- **Done when**: with a hardcoded test package, opening that app pops the lock activity within ~1s; relaunching doesn't stack duplicates; service survives swipe-away (START_STICKY) and reports correct permission booleans.

### P4 — Onboarding flow (3 days)
- [ ] Pages in spec order: animated intro/logo → topic picker (search bar, category-grouped multi-select grid, enforce 2–5, per-topic difficulty slider beginner→advanced) → app picker (two containers: selected/unselected, search) → timer screen (default 15 min) → permissions page (4 rows: name, why, status, enable button; continue gated on Usage Access + Overlay + FGS running; battery row warns but stays optional-but-nagged) → generation screen (blocking spinner while first batch lands; on success write to SQLite, then navigate home).
- [ ] Generation screen behavior: call `POST /generate` (count 30), poll job every 3s, cap ~4 min; on failure/timeout → proceed with fallback seeds + show soft warning, schedule retry.
- [ ] Persist topics/apps/settings/timer; push locked packages to native; `startMonitoring`.
- **Done when**: fresh install → complete onboarding on real device → homepage appears only after questions saved; killing app mid-onboarding restarts cleanly; enforced 2–5 topics.

### P5 — MCQ lock screen + lock-flow rules (3 days)
- [ ] `/lock` route: read package arg; load random unused question from SQLite (never network); show topic + difficulty chips.
- [ ] Answer correct → tick animation + explanation → "Continue to <app>" button → `grantUnlock(pkg, configured seconds)` → mark used + insert answer → finish activity back into app.
- [ ] Wrong → cross animation + explanation → buttons [Retry with another question] once → second wrong → only [Emergency unlock 5 min] / [Quit]; emergency inserts into `emergency_unlocks` then grants 5-min unlock; Quit → `goHome`.
- [ ] Edge cases: zero usable questions left → show fallback message + emergency/quit only (still no network on this screen); question pool refill triggered post-answer (see P6).
- **Done when**: full happy path + both failure paths demoable on device; every outcome visible in SQLite; no AI request fires while locked (assert via logs/mock server).

### P6 — Pipeline wiring: refill + monitoring integration (2 days)
- [ ] `RefillService`: after each answered question and on LearnLock resume, if usable < 15 and no inflight job → fire `POST /generate`, poll in background (dio + Riverpod async), insert validated questions, mark nothing used. Silent: no notifications.
- [ ] WorkManager periodic backup check (e.g., 6h, network-constrained) for devices that defer background work.
- [ ] Wire `setLockedPackages` whenever app selection changes; unlock expiry countdown respected by monitor service.
- **Done when**: draining pool below 15 triggers exactly one job; offline → silent failure + retry later; lock keeps working from SQLite/fallback throughout.

### P7 — Home dashboard + settings (2 days)
- [ ] Home: total answered, correct, wrong, accuracy %, emergency unlock count, restricted-app usage today (from UsageStats aggregate via new channel method `getUsageToday` — small addition), topic strength/weakness (accuracy per topic).
- [ ] Bottom nav (home / apps / settings) per spec's curved-center design.
- [ ] Settings: theme selector, timer editor, app selection entry point, permissions status section with warnings when Usage Access/Overlay/monitoring disabled (re-check on resume), all persisted locally.
- **Done when**: stats match manually-inserted fixture rows; revoking Usage Access shows warning banner on next app open.

### P8 — Deploy + hardening (2–3 days)
- [ ] Backend Dockerfile → `gcloud run deploy` (region close to users, min-instances 0 OK, concurrency default); optional Firebase Hosting rewrite proxy. Secrets via Cloud Run env / Secret Manager.
- [ ] Android release build config (shrinker, signing), ProGuard rules for Flutter engine + channels.
- [ ] OEM kill checklist doc: verify on Xiaomi/Samsung/Oppo — battery exemption prompt, autostart guidance, service resurrection after reboot (`BOOT_COMPLETED` receiver → start FGS while app foreground-exempt... note: on Android 15 BOOT_COMPLETED FGS restrictions apply; prefer re-arm on first app open).
- [ ] Known-issue triage: Pixel recents→app transition blind spot in UsageStatsManager (post-MVP: optional AccessibilityService TYPE_WINDOW_STATE_CHANGED detector, package-name-only, disclosed in Play listing).
- **Done when**: release APK runs full loop end-to-end against deployed backend; checklist doc committed.

---

## 4. Testing strategy

| Layer | Tooling | Focus |
|---|---|---|
| Backend units | pytest | validator rules (each rejection reason), clamps, job lifecycle, schema round-trip |
| Backend integration | pytest + httpx + mocked AI client | generate→poll→valid-only payload |
| Dart units | flutter_test | repos (in-mem sqlite), refill trigger logic, question-picker determinism |
| Widget tests | flutter_test | lock screen states: correct/wrong/retry/exhausted/emergency; onboarding gating (2–5 topics, continue disabled until perms) |
| Channel layer | mock platform channel in tests; real-device smoke script | permission booleans, grantUnlock expiry math |
| Manual device matrix | physical devices | lock latency (<1.5s), no stacking, OEM killers, reboot recovery, offline locking |

Run order per change: `flutter analyze` → `flutter test` (app/) ; `pytest` (backend/).

## 5. Risk register

| Risk | Impact | Mitigation |
|---|---|---|
| OEM battery killers stop FGS silently | Lock stops enforcing | Battery exemption onboarding step + START_STICKY + re-check service alive on LearnLock open + settings warning |
| UsageStats blind spots (recents on Pixels, some OEM skins) | Occasional missed lock | Acceptable for MVP; document; post-MVP accessibility detector |
| Lock activity strobe/stacking | Broken UX | Dedup guard + launch flags + singleTop (verified pattern) |
| AI latency/cost blowout on 50-q batches | Slow onboarding, $$$ | Batch ~10/call via structured outputs, cache jobs, clamp counts |
| Cloud Run cold start on refill | Refill feels slow (silent anyway) | Acceptable; job+poll hides it |
| User revokes permissions later | Silent failure | Settings-section re-check + warning banners (spec requirement) |
| Background activity launch blocked despite SAW | Lock can't appear | SAW-grant exemption verified for activity starts; keep overlay permission mandatory; if a vendor breaks it, fall back to high-priority notification tap |

## 6. Milestone map

M0 scaffold → M1 backend gen/val (P1) → M2 local-first app shell (P2) → M3 native enforcement (P3) → M4 onboarding E2E (P4) → M5 locking E2E (P5+P6) → M6 polish/deploy (P7+P8). M4 is the demo-ready checkpoint: install → onboard → lock Instagram → answer → unlock.
