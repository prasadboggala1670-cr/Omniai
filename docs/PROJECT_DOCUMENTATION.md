# Omniai project documentation

## Abstract

Omniai is a web-based village service management system for submitting and tracking community complaints. Villagers authenticate with a token-based account, submit a description of a local issue, and receive a suggested service category and department. Administrators review reports, filter the queue, update complaint status through an audited workflow, and view category and status statistics. A separate machine-learning service provides TF-IDF and Logistic Regression predictions; the backend retains a keyword classifier fallback so complaint intake remains available when the model service is unavailable.

## Problem statement

Residents often have no consistent way to report local service problems or discover whether a report has been acknowledged. Village staff may receive issues through disconnected channels, making prioritization, routing, and progress tracking difficult. Omniai centralizes complaint intake, makes updates visible to the reporter, and gives administrators a searchable, measurable work queue.

## Architecture

The browser frontend calls the Spring Boot REST API. The API validates requests, authenticates JWTs, stores village data through Spring Data JPA, and optionally calls the Python classifier. MySQL is used for persistent deployments; the `h2` profile supports isolated local demos and tests. JWT signing uses `JWT_SECRET` when configured; otherwise a random key is persisted in the ignored `backend/.local/jwt-secret.key`.

See [diagrams/architecture.mmd](diagrams/architecture.mmd), [diagrams/er.mmd](diagrams/er.mmd), and [diagrams/use-case.mmd](diagrams/use-case.mmd) for Mermaid source diagrams.

## Modules

| Module | Responsibility |
|---|---|
| Backend configuration | Datasource profiles, CORS, password encoding, service clients, and startup bootstrap |
| Authentication | Villager registration, administrator bootstrap from environment, BCrypt hashes, and signed JWTs |
| Password recovery | SMTP-delivered OTPs, hashed database records, resend/attempt throttles, one-use reset grants, and JWT revocation |
| Complaint workflow | Ownership-protected villager views, admin filters, status-transition validation, history, and statistics |
| Keyword classifier | Fast, deterministic category fallback with a confidence score |
| AI service | FastAPI health and prediction endpoints backed by TF-IDF and Logistic Regression |
| Frontend | Responsive register/login, villager report, complaint tracking, and administrator views |
| Documentation | Architecture, ER/use-case diagrams, manual test scenarios, screenshot checklist, and viva preparation |

## API summary

| Method | URL | Access | Purpose |
|---|---|---|---|
| GET | `/api/health` | Public | Backend health |
| POST | `/api/auth/register` | Public | Create a villager account |
| POST | `/api/auth/login` | Public | Authenticate and issue a JWT |
| POST | `/api/auth/password-reset/request` | Public | Request an email OTP without revealing whether the account exists |
| POST | `/api/auth/password-reset/resend` | Public | Resend an OTP after the cooldown |
| POST | `/api/auth/password-reset/verify` | Public | Verify an OTP and receive a short-lived reset grant (never returns the OTP) |
| POST | `/api/auth/password-reset/complete` | Public | Consume a reset grant and replace the BCrypt password hash |
| POST | `/api/complaints` | Villager | Submit and classify a complaint |
| GET | `/api/complaints/my` | Villager | List the signed-in villager's complaints |
| GET | `/api/complaints/{id}` | Villager | Read an owned complaint |
| GET | `/api/admin/complaints` | Admin | List complaints; optional `status`, `category`, and `department` filters |
| PATCH | `/api/admin/complaints/{id}/status` | Admin | Advance a complaint and record history |
| GET | `/api/admin/complaints/{id}/history` | Admin | Read status history |
| GET | `/api/admin/stats` | Admin | Aggregate counts by status and category |
| GET | `/health` | AI service | Report whether the classifier model is loaded |
| POST | `/predict` | AI service | Return category and confidence for complaint text |

## Complaint lifecycle

The allowed transitions are `SUBMITTED → ASSIGNED → IN_PROGRESS → RESOLVED → CLOSED`. The API rejects any other transition and records each accepted change, its actor, time, and optional note. A villager can access only their own complaint records; administrative routes require the `ADMIN` role.

## Classification

The backend first calls the optional AI service. Predictions below the configured `app.classifier.confidence-threshold` (default `0.55`) or unavailable/unusable responses fall back to keyword classification. The sample corpus contains 150 labeled records (25 per category). `ai-service/evaluate.py` makes a stratified 80/20 train/test split using seed 42, fits only on the training rows, removes normalized test sentences that occur in training, and reports accuracy, macro precision/recall, and the confusion matrix.

The measured held-out run used 120 training rows and 30 test rows (five per category); no overlapping test sentences were removed. Accuracy was **0.5667**, macro precision **0.4762**, and macro recall **0.5667**. The confusion matrix below is rows=actual and columns=predicted, in category order `ELECTRICITY, HEALTH, OTHER, ROADS, SANITATION, WATER`.

| Actual \ Predicted | Electricity | Health | Other | Roads | Sanitation | Water |
|---|---:|---:|---:|---:|---:|---:|
| Electricity | 0 | 1 | 1 | 1 | 1 | 1 |
| Health | 0 | 5 | 0 | 0 | 0 | 0 |
| Other | 0 | 0 | 4 | 0 | 0 | 1 |
| Roads | 1 | 0 | 0 | 4 | 0 | 0 |
| Sanitation | 0 | 0 | 1 | 2 | 2 | 0 |
| Water | 0 | 1 | 1 | 0 | 1 | 2 |

These are small-sample synthetic-data metrics, not production estimates. The Java keyword-classifier test contains 35 explicit examples, including ambiguous and no-keyword cases; all 35 passed in the verified test run.

## Database and security

The default `dev` profile targets MySQL. Use the `h2` profile alongside `dev` for a disposable in-memory database. For MySQL, prepare the local database/user through the project's setup procedure, keep the MySQL password only in the ignored `backend/src/main/resources/application-local.properties`, and run `.\scripts\demo.ps1 -DatabaseProfile MySQL`. This task did not connect to MySQL because no local credential was verified; the default H2 demo is independently testable.

Passwords are stored as BCrypt hashes. Admin bootstrap credentials are read from `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD`; no default admin or hard-coded password exists. `JWT_SECRET` may provide a Base64-encoded key; otherwise the backend generates a random 256-bit signing key and persists it in the ignored `backend/.local/jwt-secret.key`. The file and its containing directory are restricted to the current account; tokens remain verifiable after a restart. Do not put credentials in source control or logs.

Password recovery stores BCrypt-hashed OTPs in the `password_reset` table, expires OTPs after five minutes, permits five incorrect attempts, enforces a 60-second resend cooldown and caps sends at five per account per hour. SMTP host, port, authentication, TLS, sender, and credentials are configured through the environment variables described in the README. OTPs are sent only by SMTP and are never returned by API responses or written to application logs. OTP verification returns a short-lived random reset grant; only its SHA-256 hash is stored. Completing a reset increments the user's token version, invalidating previously issued JWTs. Reset passwords require uppercase, lowercase, a number, a special character, and 8–72 characters.

## Local startup

From the project root, `.\scripts\run-all.ps1` opens visible PowerShell windows for the backend (8080), frontend (5500), and AI service (8000). The backend window reads `%LOCALAPPDATA%\Omniai\admin-login.txt` without displaying values; it supports `email=...` and `password=...` or the `OMNIAI_ADMIN_EMAIL=...` and `OMNIAI_ADMIN_PASSWORD=...` keys. The file remains outside the repository. Run `.\scripts\stop-all.ps1` to stop the tracked process trees and check all three ports.

## Test cases

The backend test suite passed **46 tests with 0 failures and 0 errors** after the password recovery changes. In addition to classifier and complaint workflow coverage, five HTTP integration tests cover the OTP reset flow, resend cooldown, generic response for unknown accounts, SMTP failure response, incorrect-attempt lockout, OTP expiry, password replacement, and invalidation of prior JWTs. SMTP is mocked in automated tests; a working SMTP provider is required for real email delivery. The 25 manual and API scenarios are listed in [test-cases/TEST_CASES.md](test-cases/TEST_CASES.md).

## Screenshot checklist

Capture the screens listed in [screenshots/CHECKLIST.md](screenshots/CHECKLIST.md) and follow [screenshots/SCREENSHOT_GUIDE.md](screenshots/SCREENSHOT_GUIDE.md), using only synthetic demo data. Do not include real resident information, access tokens, passwords, or other credentials in screenshots.

## Conclusion

Omniai provides a single workflow for reporting community issues, assigning them to service categories, and tracking administrative progress. The role-protected API and status history support accountability, while the H2 profile makes local demos repeatable without a configured database.

## Limitations

- The 150 labeled examples are synthetic and small; the held-out score is unstable and must not be presented as production accuracy.
- The keyword classifier relies on a compact manually curated vocabulary and can miss local spellings, context, and multilingual reports.
- MySQL mode is configured but was not connected during this verification; H2 is the database used for verified tests/demo.
- The prototype has no production deployment, monitoring, notification, or data-retention controls.

## Future scope: seven additional AI ideas

1. Translate multilingual complaints into a common language while preserving the original text.
2. Detect duplicate reports about the same issue and location.
3. Rank urgency from complaint text and verified safety/service criteria.
4. Predict service-area hotspots using geospatial complaint history.
5. Classify issue photos to supplement text reports.
6. Recommend a response template or department using resolved-case history.
7. Detect sentiment and emerging service trends over time, with human review.

## Viva questions

1. What village-service problem does Omniai address?
2. How does registration assign a villager role, and how is an administrator provisioned?
3. How are passwords protected at rest?
4. How does `JwtAuthenticationFilter` authenticate a request?
5. How does `JwtService` obtain and persist its signing key?
6. Which role checks protect administrator APIs?
7. How does the keyword classifier count matches and apply its confidence threshold?
8. What does the system do when the AI service is unavailable or uncertain?
9. How are TF-IDF and Logistic Regression used by the Python service?
10. How does the evaluation prevent train/test sentence overlap?
11. Why is the 150-row evaluation not a production accuracy estimate?
12. Which complaint status transitions are allowed, and where is history recorded?
13. How does the API ensure that villagers can only read their own complaints?
14. Why are both H2 and MySQL profiles supported?
15. What changes are needed before production use?

See [VIVA_GUIDE.md](VIVA_GUIDE.md) for a timed presentation script, answers grounded in the implementation, follow-up questions, and a project summary.
