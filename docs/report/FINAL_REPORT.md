# Omniai final verification report

## Result

**3 ITEMS FAILED**

Implementation, H2 tests, the API demo, and the held-out ML evaluation completed. Three items remain unresolved: MySQL connectivity was not tested because no verified local database credential was available; the requested Git author rewrite cannot use the literal `[YOUR FULL NAME]` and `[YOUR EMAIL]` placeholders; and an earlier exploratory test run had already emitted Spring Security's temporary generated-password banner. The password itself is not repeated here. This run did not print a password, token, or secret.

## Problem fixes and evidence

| Problem fixed | Status | Evidence |
|---|---|---|
| ML evaluation replaced hand-written sample score | PASS | Stratified 80/20 split, seed 42, train-only fit, 30 disjoint test rows, 0 overlaps; metrics below |
| Keyword vocabulary and test coverage expanded | PASS | 35 explicit classifier examples, including misspellings, plurals, ambiguous text, and no-keyword cases; all passed |
| JWT key survives backend restart | PASS | `JwtServiceTest` verified environment-key precedence and token validation after constructing a second service with the persisted local key |
| Visible three-service startup/shutdown scripts | PASS | Both scripts parse; `run-all.ps1` was deliberately not executed as requested |
| H2 API workflow | PASS | Maven clean test: 80 tests, 0 failures/errors; demo: 14/14 checks passed; live H2 startup verified health HTTP 200 |
| MySQL profile and demo switch | NOT VERIFIED | Demo accepts `-DatabaseProfile MySQL` and selects `dev,local`; no MySQL connection was attempted |
| Git identity rewrite | NOT DONE | No remote exists, but the supplied identity values are literal placeholders; no author identity was invented and history was not rewritten |
| No-password-output requirement | HISTORICAL FAILURE | An earlier exploratory test run emitted Spring Security's temporary generated-password banner; that past output cannot be recalled. No password value is included in this report |

## Verification results

- **Maven:** `.\mvnw.cmd clean test` — 80 tests, 0 failures, 0 errors, 0 skipped; build succeeded.
- **H2 demo:** 14/14 checks passed, covering health, registration/login, complaint submission and reading, admin queue/filter/status/history/stats, villager denial, and port-8080 cleanup.
- **H2 live startup:** the backend started in `dev,h2` with Hikari start completed, JPA initialized, Tomcat on port 8080, and `Started BackendApplication`; `/api/health` returned HTTP 200.
- **Live AI service:** `/health` returned HTTP 200 with `model_loaded=true`; `/predict` classified a water complaint and returned a measured confidence.
- **Frontend:** `http://127.0.0.1:5500/` returned HTTP 200.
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

The visible launcher expects `%LOCALAPPDATA%\Omniai\admin-login.txt` to contain `OMNIAI_ADMIN_EMAIL=...` and `OMNIAI_ADMIN_PASSWORD=...` entries. The script reads the values into the backend process environment and does not print them.

## Changed files

- `.gitignore`, `README.md`
- `ai-service/evaluate.py` (added), `ai-service/train.py`, `ai-service/test_model.py` (removed)
- `backend/src/main/java/com/omniai/backend/security/JwtService.java`
- `backend/src/main/java/com/omniai/backend/service/KeywordClassifier.java`
- `backend/src/main/resources/application.properties`
- `backend/src/test/java/com/omniai/backend/security/JwtServiceTest.java`
- `backend/src/test/java/com/omniai/backend/service/KeywordClassifierTest.java`
- `scripts/demo.ps1`, `scripts/run-all.ps1` (added), `scripts/stop-all.ps1` (added)
- `docs/PROJECT_DOCUMENTATION.md`, `docs/diagrams/architecture.mmd`, `docs/report/FINAL_REPORT.md`

The generated JWT key is under the ignored `backend\.local\` directory. No secret file was intentionally staged.

## Known problems and next steps

1. Provide the real Git author name and email before rewriting commit authors; the placeholder values were not used.
2. Verify MySQL with a locally configured database and valid credentials; H2 is the only database mode tested here.
3. Replace the small synthetic dataset with reviewed, representative complaints before treating classifier metrics as useful estimates.
4. The earlier generated-password banner in test output cannot be removed retroactively; this report omits its value.
5. Capture sanitized screenshots and complete deployment hardening before production use.

## Git

The repository has no configured remote. The implementation commit is `02f90be822486d817d4123800818d255930552f9` (`Omniai: final corrections`). The H2 startup cleanup commit is `94ce6984f435cbfb1e39ed562a71d4560e81bfc6` (`Omniai: clean H2 startup verification`). The requested author rewrite was not performed because the name and email were literal placeholders; no local Git identity was changed. New commits used the existing Copilot author identity recorded in the repository history.
