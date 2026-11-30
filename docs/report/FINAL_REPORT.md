# Omniai final verification report

## Result

**3 ITEMS REMAIN**

Implementation, H2 tests, the API demo, and the held-out ML evaluation completed. Three items remain: MySQL connectivity was not tested because no verified local database credential was available; real SMTP delivery needs provider settings and was not tested; and a previous exploratory run had emitted Spring Security's temporary generated-password banner. That historical output cannot be recalled; this run printed no password, token, or secret.

## Problem fixes and evidence

| Problem fixed | Status | Evidence |
|---|---|---|
| ML evaluation replaced hand-written sample score | PASS | Stratified 80/20 split, seed 42, train-only fit, 30 disjoint test rows, 0 overlaps; metrics below |
| Keyword vocabulary and test coverage expanded | PASS | 35 explicit classifier examples, including misspellings, plurals, ambiguous text, and no-keyword cases; all passed |
| Electricity phrase classified correctly when ML predicts OTHER | PASS | Added `street light not working` keyword and keyword fallback for ML `OTHER`; focused regression test passes |
| JWT key survives backend restart | PASS | `JwtServiceTest` verified environment-key precedence and token validation after constructing a second service with the persisted local key |
| Visible three-service startup/shutdown scripts | PASS | Both scripts parse; credential loader supports local `email`/`password` fields and environment-variable keys |
| H2 API workflow | PASS | Current admin flow verified registration, classification, queue visibility, status/note/history, statistic delta, and villager visibility |
| Password reset flow | PASS | Five HTTP integration tests cover hashed OTP storage, generic unknown-email response, expiry, attempt limit, resend cooldown, SMTP failure response, password replacement, and prior JWT invalidation |
| Real SMTP delivery | NOT VERIFIED | No SMTP provider credentials were configured; tests use a mocked `JavaMailSender` |
| MySQL profile and demo switch | NOT VERIFIED | Demo accepts `-DatabaseProfile MySQL` and selects `dev,local`; no MySQL connection was attempted |
| Git identity rewrite | PASS | Reachable commit authors and committers use `prasad <prasadboggala1670@gmail.com>`; no Copilot co-author trailer remains |
| Historical password-output event | HISTORICAL ISSUE | A previous exploratory run emitted Spring Security's generated-password banner; this event cannot be undone. This admin-flow run did not print or log credentials or tokens |
| Documentation guides | PASS | Added screenshot guide and viva guide with 15 code-grounded answers and measured project results |

## Verification results

- **Maven:** `.\mvnw.cmd clean test` — 46 tests, 0 failures, 0 errors, 0 skipped; build succeeded.
- **H2 demo:** 14/14 checks passed, covering health, registration/login, complaint submission and reading, admin queue/filter/status/history/stats, villager denial, and port-8080 cleanup.
- **H2 live startup:** the backend started in `dev,h2` with Hikari start completed, JPA initialized, Tomcat on port 8080, and `Started BackendApplication`; `/api/health` returned HTTP 200.
- **Live AI service:** `/health` returned HTTP 200 with `model_loaded=true`; `/predict` classified a water complaint and returned a measured confidence.
- **Frontend:** `http://127.0.0.1:5500/` returned HTTP 200.
- **Admin flow:** registered a synthetic villager (HTTP 201), logged in, submitted `water pipe leaking near the school` as `WATER` (HTTP 201), and logged in as admin. The complaint appeared in the WATER queue; changing it to `ASSIGNED` returned HTTP 200, and history contained the update note. Statistics verified `SUBMITTED` decreased by one and `ASSIGNED` increased by one. The villager logged in again and fetched the complaint as `ASSIGNED`.
- **Browser pages:** the landing page and all six frontend pages returned HTTP 200 with **0 console errors**. Authenticated requests were exercised against the real API to avoid exposing the local admin password or JWT through browser tooling.
- **Cleanup:** all services launched for this run were stopped; ports 8080, 5500, and 8000 were free.

| Admin-flow step | Result | Evidence |
|---|---|---|
| Villager registration and sign-in | PASS | `POST /api/auth/register` HTTP 201 (`VILLAGER`); login HTTP 200 |
| Complaint submission | PASS | `POST /api/complaints` HTTP 201; category `WATER`, initial status `SUBMITTED` |
| Admin sign-in and queue | PASS | Admin login HTTP 200; `GET /api/admin/complaints?category=WATER` returned the complaint |
| Status update and history | PASS | `PATCH /api/admin/complaints/{id}/status` HTTP 200; status `ASSIGNED`; history verified the note `Assigned to water team for inspection.` |
| Statistics | PASS | Before/after API responses verified `SUBMITTED` decreased by 1 and `ASSIGNED` increased by 1 |
| Villager confirmation | PASS | Villager logged in again; `GET /api/complaints/my` returned the same complaint as `ASSIGNED` |

## Admin dashboard browser test

Playwright ran the live UI flow in one browser window against the `dev,h2` backend. A disposable admin was bootstrapped from process-only environment variables; the real local admin credential file was not read. No password or token was captured. The electricity complaint initially returned `OTHER`; the classifier was corrected to consult the keyword classifier when ML predicts `OTHER`, and the flow was rerun successfully.

| Step | Result | Evidence |
|---|---|---|
| Services | PASS | Backend `/api/health`, AI `/health`, and frontend `/` all returned HTTP 200 |
| Villager registration and login | PASS | Registration confirmation; villager dashboard loaded |
| Water complaint | PASS | `Water pipe leaking near the school` classified as `WATER` |
| Electricity complaint | PASS | `Street light not working on main road` classified as `ELECTRICITY` after classifier fix |
| Villager complaint list | PASS | Both complaints were visible |
| Admin dashboard | PASS | Dashboard loaded; total count was 2; status/category chart values were numeric; both complaints were listed |
| Category and status filters | PASS | `ELECTRICITY + SUBMITTED` and `WATER + SUBMITTED` each returned only the matching complaint |
| Admin assignment and statistics | PASS | Water complaint changed to `ASSIGNED` with note `Assigned to water team`; chart showed `ASSIGNED=1`, `SUBMITTED=1` |
| Villager confirmation | PASS | My complaints showed the water complaint as `ASSIGNED` |
| Logout and console | PASS | Signed out to landing page; 0 browser console/page errors |
| Cleanup | PASS | Started services stopped; ports 8080, 5500, and 8000 confirmed free |

Viewport screenshots were reviewed; none shows a password, token, or browser storage:

1. `docs/screenshots/images/01-landing.png`
2. `docs/screenshots/images/02-register.png`
3. `docs/screenshots/images/03-login.png`
4. `docs/screenshots/images/04-villager-dashboard.png`
5. `docs/screenshots/images/05-submit-water.png`
6. `docs/screenshots/images/06-my-complaints.png`
7. `docs/screenshots/images/07-admin-dashboard.png`
8. `docs/screenshots/images/08-admin-status-update.png`
9. `docs/screenshots/images/09-admin-assigned.png`
10. `docs/screenshots/images/10-villager-assigned.png`

## Password recovery implementation and verification

The login page now links to the forgot-password, OTP verification, and reset-password pages. A Playwright UI run exercised those page transitions with an in-browser API stub and checked the password strength meter, show/hide control, and mismatch validation; it reported **0 page errors and 0 console errors**. The backend integration tests exercise the real HTTP, database, BCrypt, and password-login flow with a mocked SMTP sender. The old password and pre-reset JWT were rejected after the reset, and the new password was accepted. OTPs and reset credentials were not printed or stored in test artifacts.

Real SMTP delivery was not exercised because no SMTP provider settings were supplied. Configure `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_AUTH`, `SMTP_STARTTLS`, and `SMTP_FROM` in the backend process environment as documented in `README.md` before using password recovery with real accounts.

- **Keyword classifier:** 35/35 expected classifications passed. This is a focused behavior test, not a population accuracy estimate.
- **ML held-out evaluation:** 120 training rows, 30 test rows, 5 per category, 0 normalized test/training overlaps. Dataset is small and synthetic.

| Held-out metric | Result |
|---|---:|
| Accuracy | 0.5667 |
| Macro precision | 0.4762 |
| Macro recall | 0.5667 |

Confusion matrix (rows=actual, columns=predicted; order: `ELECTRICITY, HEALTH, OTHER, ROADS, SANITATION, WATER`):

| Actual \ Predicted | Electricity | Health | Other | Roads | Sanitation | Water |
|---|---:|---:|---:|---:|---:|---:|
| Electricity | 0 | 1 | 1 | 1 | 1 | 1 |
| Health | 0 | 5 | 0 | 0 | 0 | 0 |
| Other | 0 | 0 | 4 | 0 | 0 | 1 |
| Roads | 1 | 0 | 0 | 4 | 0 | 0 |
| Sanitation | 0 | 0 | 1 | 2 | 2 | 0 |
| Water | 0 | 1 | 1 | 0 | 1 | 2 |

## Database mode

**H2 in-memory (`dev,h2`)** was used for the tests and demo. MySQL (`dev,local`) is selectable but not verified against a live server in this run. No MySQL password was read, printed, or logged by this run.

## Commands

Run from the project root unless a working directory is shown:

```powershell
# Open three visible windows; administrator entries are read locally by the backend window
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\run-all.ps1

# Stop recorded Omniai process trees and check ports 8080, 5500, and 8000
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\stop-all.ps1

# Backend (from backend\)
.\mvnw.cmd spring-boot:run "-Dspring-boot.run.profiles=dev,h2"

# Frontend (from frontend\)
py -m http.server 5500

# AI service (from ai-service\, after installing requirements and training)
.\.venv\Scripts\python.exe train.py
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000

# Tests (from backend\)
.\mvnw.cmd clean test

# H2 demo (from the project root)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\demo.ps1

# MySQL demo after local MySQL setup (from the project root)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\demo.ps1 -DatabaseProfile MySQL

# Held-out evaluation (from ai-service\)
.\.venv\Scripts\python.exe evaluate.py
```

For MySQL, prepare the local database and the ignored `backend\src\main\resources\application-local.properties` using the existing project setup process. Do not copy its contents into source control or logs. `scripts\demo.ps1 -DatabaseProfile MySQL` selects `dev,local`.

The visible launcher reads `%LOCALAPPDATA%\Omniai\admin-login.txt`, supporting `email=...` and `password=...` (or `OMNIAI_ADMIN_EMAIL=...` and `OMNIAI_ADMIN_PASSWORD=...`). Values are loaded into the backend process environment and are not printed.

## Changed files

- `.gitignore`, `README.md`
- `ai-service/evaluate.py` (added), `ai-service/train.py`, `ai-service/test_model.py` (removed)
- `backend/src/main/java/com/omniai/backend/security/JwtService.java`
- `backend/src/main/java/com/omniai/backend/service/ComplaintClassifierService.java`, `KeywordClassifier.java`, `PasswordResetService.java`
- `backend/src/main/java/com/omniai/backend/controller/AuthController.java`
- `backend/src/main/java/com/omniai/backend/config/MailConfiguration.java`
- `backend/src/main/java/com/omniai/backend/entity/PasswordReset.java`, `User.java`
- `backend/src/main/java/com/omniai/backend/repository/PasswordResetRepository.java`
- `backend/src/main/resources/application.properties`
- `backend/src/test/java/com/omniai/backend/security/JwtServiceTest.java`
- `backend/src/test/java/com/omniai/backend/controller/PasswordResetIntegrationTest.java`
- `frontend/pages/login.html`, `forgot-password.html`, `verify-otp.html`, `reset-password.html`
- `frontend/js/api.js`, `auth-flow.js`, `frontend/css/style.css`
- `backend/src/test/java/com/omniai/backend/service/ComplaintClassifierServiceTest.java` (new), `KeywordClassifierTest.java`
- `scripts/demo.ps1`, `scripts/run-all.ps1` (added), `scripts/stop-all.ps1` (added)
- `docs/PROJECT_DOCUMENTATION.md`, `docs/diagrams/architecture.mmd`, `docs/report/FINAL_REPORT.md`
- `docs/screenshots/CHECKLIST.md`, `docs/screenshots/SCREENSHOT_GUIDE.md` (new), `docs/screenshots/images/*.png` (10 new), `docs/VIVA_GUIDE.md` (new)
- `README.md`

The generated JWT key is under the ignored `backend\.local\` directory. No secret file was intentionally staged.

## Known problems and next steps

1. Verify MySQL with a locally configured database and valid credentials; H2 is the only database mode tested here.
2. Configure and verify real SMTP delivery for password recovery; automated tests use a mocked sender.
3. Replace the small synthetic dataset with reviewed, representative complaints before treating classifier metrics as useful estimates.
4. The earlier generated-password banner in test output cannot be removed retroactively; this report omits its value.
5. Capture sanitized screenshots and complete deployment hardening before production use.

## Git

The repository has no configured remote. The implementation commit is `5950156` (`Omniai: final corrections`). The H2 startup cleanup commit is `86c0978` (`Omniai: clean H2 startup verification`). The rewritten commits use the repository-local identity `prasad <prasadboggala1670@gmail.com>`.
