# Omniai final verification report

## Result

**NOT COMPLETE: 1 SAFETY CHECK FAILED**

All implementation, test, API, and cleanup checks passed. However, an early exploratory test run emitted Spring Security's temporary development password banner before the default user was disabled. The application configuration was corrected and subsequent runs were clean, but the earlier output cannot be recalled; therefore the strict no-password-output requirement was not fully met.

Implementation commit: `64f59a58b76424f04f0b248b505061bd6269a368` (`Omniai: completed project`).

## Module status

| Module | Status | Evidence |
|---|---|---|
| Entities and repositories | PASS | JPA context initializes; the API integration flow persists and reads users and complaints |
| Authentication and authorization | PASS | Register/login and JWT workflow passed; villager access to admin routes returned 403 |
| Complaint workflow | PASS | Submit, own list/detail, admin filters, status update, history, and stats passed in the demo |
| Keyword classifier | PASS | 20/20 representative category examples correct; two additional edge cases passed |
| Frontend | PASS | Six pages loaded in browser verification with no final page errors; workflow APIs passed |
| Python ML service | PASS | 150 balanced CSV records; `/health` and `/predict` returned successfully; hand-written sample score 30/30 (not an independent accuracy estimate) |
| Documentation | PASS | Architecture, ER/use-case diagrams, module guide, 25 test cases, screenshot checklist, conclusion/future scope, and 25 viva questions added |
| Automated tests | PASS | `mvn clean test`: 24 tests, 0 failures, 0 errors |
| Demo script | PASS | 14/14 API and cleanup checks passed; port 8080 was free at completion |
| Git safety | PASS | Local properties, Maven output/logs, and Python virtual environment are ignored and absent from status |
| No-password-output constraint | FAIL | One early test output included Spring Security's ephemeral generated development-password banner; later output verified the banner absent |

## API endpoint verification

| Method | URL | Role | Tested | Result |
|---|---|---|---|---|
| GET | `/api/health` | Public | Demo | PASS, HTTP 200 |
| POST | `/api/auth/register` | Public | Demo + integration test | PASS, HTTP 201; villager role assigned |
| POST | `/api/auth/login` | Public | Demo + integration test | PASS, HTTP 200 |
| POST | `/api/complaints` | Villager | Demo + integration test | PASS, HTTP 201; water example classified |
| GET | `/api/complaints/my` | Villager | Demo + integration test | PASS, HTTP 200; caller's complaint found |
| GET | `/api/complaints/{id}` | Villager | Demo | PASS, HTTP 200 for owner |
| GET | `/api/admin/complaints` | Admin | Demo | PASS, HTTP 200 |
| GET | `/api/admin/complaints?status=ASSIGNED&category=WATER&department=Water%20Supply` | Admin | Demo | PASS, filtered complaint found |
| PATCH | `/api/admin/complaints/{id}/status` | Admin | Demo + integration test | PASS, HTTP 200; status advanced to `ASSIGNED` |
| GET | `/api/admin/complaints/{id}/history` | Admin | Demo | PASS, HTTP 200; status change found |
| GET | `/api/admin/stats` | Admin | Demo | PASS, HTTP 200 |
| GET | `/api/admin/stats` | Villager | Demo | PASS, HTTP 403 as expected |
| GET | `/health` | Public (AI service) | HTTP request | PASS, model loaded |
| POST | `/predict` | Public (AI service) | HTTP request | PASS, category and confidence returned |

## Classifier results

- Keyword classifier: **20/20** hand-written representative cases correct; two ambiguity/unknown-text edge cases passed. These cases check selected keyword behavior rather than estimate generalization accuracy.
- TF-IDF + Logistic Regression: **30/30** hand-written sample cases classified as expected. One normalized sample is an exact duplicate of a training row; this is not a held-out evaluation and is not a trustworthy estimate of generalization accuracy.
- Training set: **150** original sample rows, balanced at 25 rows for each of six categories.
- The AI sample prediction returned confidence `0.379`, below the configured `0.55` backend threshold; the backend therefore uses its keyword fallback for that low-confidence example.
- The 20 keyword examples were authored in the Java parameterized test; none exactly match a normalized training row. The 30 ML examples were authored as a separate Python list; one exactly matches a normalized training row. Examples are synthetic, deliberately clear category examples, and are not a representative independent dataset.

## Database mode

**H2 in-memory (`dev,h2`)** was used because the local MySQL password was not configured in the prior environment audit. MySQL connectivity was not tested. No local password value was read or included in this report.

## Commands

Run each command from the directory shown.

```powershell
# Backend, from backend\
.\mvnw.cmd spring-boot:run "-Dspring-boot.run.profiles=dev,h2"

# Frontend, from frontend\ (separate terminal)
py -m http.server 5500

# AI service, from ai-service\
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe train.py
.\.venv\Scripts\python.exe test_model.py
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000

# Backend tests, from backend\
.\mvnw.cmd clean test

# End-to-end demo, from the project root
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\demo.ps1
```

For administrator login, provide `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD` to the backend process environment before startup. Do not put credentials in command history, source files, screenshots, or logs. The demo creates temporary credentials in memory and does not print them.

## Files created or included in the implementation commit

All 101 Git-visible project files included in the implementation commit are listed below. The ignored local properties file and generated build/virtual-environment output are intentionally excluded.

### Root

- `.gitignore`
- `README.md`

### AI service

- `ai-service/app/main.py`
- `ai-service/app/model.py`
- `ai-service/data/complaints.csv`
- `ai-service/models/.gitkeep`
- `ai-service/models/complaint_classifier.joblib`
- `ai-service/requirements.txt`
- `ai-service/test_model.py`
- `ai-service/train.py`

### Backend

- `backend/.mvn/wrapper/maven-wrapper.properties`
- `backend/mvnw`
- `backend/mvnw.cmd`
- `backend/pom.xml`
- `backend/src/main/java/com/omniai/backend/BackendApplication.java`
- `backend/src/main/java/com/omniai/backend/config/AdminBootstrap.java`
- `backend/src/main/java/com/omniai/backend/config/DepartmentBootstrap.java`
- `backend/src/main/java/com/omniai/backend/config/RestClientConfig.java`
- `backend/src/main/java/com/omniai/backend/config/SecurityConfig.java`
- `backend/src/main/java/com/omniai/backend/config/package-info.java`
- `backend/src/main/java/com/omniai/backend/controller/AdminController.java`
- `backend/src/main/java/com/omniai/backend/controller/AuthController.java`
- `backend/src/main/java/com/omniai/backend/controller/ComplaintController.java`
- `backend/src/main/java/com/omniai/backend/controller/HealthController.java`
- `backend/src/main/java/com/omniai/backend/controller/package-info.java`
- `backend/src/main/java/com/omniai/backend/dto/ApiError.java`
- `backend/src/main/java/com/omniai/backend/dto/AuthResponse.java`
- `backend/src/main/java/com/omniai/backend/dto/Classification.java`
- `backend/src/main/java/com/omniai/backend/dto/ComplaintCreateRequest.java`
- `backend/src/main/java/com/omniai/backend/dto/ComplaintHistoryResponse.java`
- `backend/src/main/java/com/omniai/backend/dto/ComplaintResponse.java`
- `backend/src/main/java/com/omniai/backend/dto/LoginRequest.java`
- `backend/src/main/java/com/omniai/backend/dto/RegisterRequest.java`
- `backend/src/main/java/com/omniai/backend/dto/StatsResponse.java`
- `backend/src/main/java/com/omniai/backend/dto/StatusUpdateRequest.java`
- `backend/src/main/java/com/omniai/backend/dto/UserResponse.java`
- `backend/src/main/java/com/omniai/backend/dto/package-info.java`
- `backend/src/main/java/com/omniai/backend/entity/Complaint.java`
- `backend/src/main/java/com/omniai/backend/entity/ComplaintHistory.java`
- `backend/src/main/java/com/omniai/backend/entity/Department.java`
- `backend/src/main/java/com/omniai/backend/entity/User.java`
- `backend/src/main/java/com/omniai/backend/entity/package-info.java`
- `backend/src/main/java/com/omniai/backend/enums/Category.java`
- `backend/src/main/java/com/omniai/backend/enums/ComplaintStatus.java`
- `backend/src/main/java/com/omniai/backend/enums/Role.java`
- `backend/src/main/java/com/omniai/backend/enums/package-info.java`
- `backend/src/main/java/com/omniai/backend/exception/ApiExceptionHandler.java`
- `backend/src/main/java/com/omniai/backend/exception/package-info.java`
- `backend/src/main/java/com/omniai/backend/mapper/package-info.java`
- `backend/src/main/java/com/omniai/backend/repository/ComplaintHistoryRepository.java`
- `backend/src/main/java/com/omniai/backend/repository/ComplaintRepository.java`
- `backend/src/main/java/com/omniai/backend/repository/DepartmentRepository.java`
- `backend/src/main/java/com/omniai/backend/repository/UserRepository.java`
- `backend/src/main/java/com/omniai/backend/repository/package-info.java`
- `backend/src/main/java/com/omniai/backend/security/JwtAuthenticationFilter.java`
- `backend/src/main/java/com/omniai/backend/security/JwtService.java`
- `backend/src/main/java/com/omniai/backend/security/package-info.java`
- `backend/src/main/java/com/omniai/backend/service/AuthService.java`
- `backend/src/main/java/com/omniai/backend/service/ComplaintClassifierService.java`
- `backend/src/main/java/com/omniai/backend/service/ComplaintService.java`
- `backend/src/main/java/com/omniai/backend/service/KeywordClassifier.java`
- `backend/src/main/java/com/omniai/backend/service/package-info.java`
- `backend/src/main/resources/application-dev.properties`
- `backend/src/main/resources/application-h2.properties`
- `backend/src/main/resources/application-prod.properties`
- `backend/src/main/resources/application.properties`
- `backend/src/main/resources/data.sql`
- `backend/src/main/resources/db/init.sql`
- `backend/src/test/java/com/omniai/backend/controller/.gitkeep`
- `backend/src/test/java/com/omniai/backend/controller/ApiWorkflowIntegrationTest.java`
- `backend/src/test/java/com/omniai/backend/repository/.gitkeep`
- `backend/src/test/java/com/omniai/backend/security/JwtServiceTest.java`
- `backend/src/test/java/com/omniai/backend/service/.gitkeep`
- `backend/src/test/java/com/omniai/backend/service/KeywordClassifierTest.java`
- `backend/src/test/resources/application.properties`

### Documentation

- `docs/PROJECT_DOCUMENTATION.md`
- `docs/diagrams/.gitkeep`
- `docs/diagrams/architecture.mmd`
- `docs/diagrams/er.mmd`
- `docs/diagrams/use-case.mmd`
- `docs/report/.gitkeep`
- `docs/screenshots/.gitkeep`
- `docs/screenshots/CHECKLIST.md`
- `docs/test-cases/.gitkeep`
- `docs/test-cases/TEST_CASES.md`

### Frontend

- `frontend/css/style.css`
- `frontend/index.html`
- `frontend/js/admin.js`
- `frontend/js/api.js`
- `frontend/js/auth.js`
- `frontend/js/complaints.js`
- `frontend/pages/admin-dashboard.html`
- `frontend/pages/login.html`
- `frontend/pages/my-complaints.html`
- `frontend/pages/register.html`
- `frontend/pages/submit-complaint.html`
- `frontend/pages/villager-dashboard.html`

### Scripts

- `scripts/demo.ps1`
- `scripts/reset-root-password.ps1`
- `scripts/root-setup.ps1`
- `scripts/setup-and-verify.ps1`

## Known issues and next steps

- Configure MySQL credentials locally and validate the `dev` profile against a real MySQL server before deployment. The local secret file remains ignored.
- The 150-row training set and 30 hand-written sample check are synthetic and small; the sample check includes one exact training-row duplicate and is not a proper held-out evaluation. Collect reviewed, representative examples and evaluate with a stratified, disjoint test set before relying on model confidence in production.
- The sample AI confidence was below the configured threshold, so the tested request correctly used keyword fallback. Tune the threshold only after evaluating representative validation data.
- The local Maven test runtime was Java 21; compilation uses `--release 17`. Run with a Java 17 runtime as a final deployment compatibility check.
- One early exploratory test run, before the database-backed `UserDetailsService` was wired, emitted Spring Security's temporary generated development-password banner. That test process ended; the configuration was corrected, and later test/startup logs confirmed the banner was absent. The generated value is not repeated here, but the earlier output cannot be recalled.
- Capture the requested screenshots using synthetic data and follow the sanitization checklist.
