# Omniai viva guide

Use only synthetic demo accounts and complaints. Never display a password, token, admin credential file, or browser storage during the presentation.

## Five-minute demonstration

| Time | Exact click order and action | What to say |
|---|---|---|
| 0:00–0:25 | Open `http://localhost:5500/`. | “Omniai gives villagers one place to report service issues and lets administrators track the work.” |
| 0:25–1:00 | Click **Create an account**. Enter name `Demo Villager`, email `villager.demo@example.test`, and enter a private demo password without showing or recording it. Click **Create account**. | “Public registration always creates a villager account; users cannot register themselves as administrators.” |
| 1:00–1:25 | Click **Sign in**, enter the same synthetic email and private password, and click **Sign in**. | “Successful authentication returns a signed token; the frontend uses it for authenticated API calls.” |
| 1:25–2:05 | On the villager dashboard, click **Submit a complaint**. Enter title `Water pipe leak near school` and description `water pipe leaking near the school`; click **Send complaint**. | “The backend asks the optional AI model first and uses the keyword classifier when its confidence is low or the service is unavailable.” |
| 2:05–2:30 | Click **My complaints**. | “The report is initially `SUBMITTED`, and this view is restricted to the signed-in villager’s own complaints.” |
| 2:30–2:50 | Click **Sign out**, return to **Sign in**, and use the administrator account provisioned locally. Never show or copy its credentials. | “Administrator bootstrap reads credentials from the backend process environment; there is no public admin-registration path.” |
| 2:50–3:25 | On **Village service desk**, select category `WATER` and click **Filter**. Point to the synthetic complaint and the status/category charts. | “The admin queue supports status, category, and department filters. The charts summarize the persisted queue.” |
| 3:25–4:05 | On that complaint card, choose `ASSIGNED`, enter note `Assigned to water team for inspection.`, and click **Update**. | “Status transitions are validated, and each accepted change is recorded with its actor and optional note.” |
| 4:05–4:25 | Point to the refreshed `ASSIGNED` badge and status counts. | “After assignment, the statistics refresh and show the change from submitted to assigned.” |
| 4:25–4:50 | Sign out. Sign in again as `villager.demo@example.test` with the same private password. Open **My complaints**. | “The villager sees the same report with its updated status; another villager cannot read this account’s report.” |
| 4:50–5:00 | Close with the results and limitations. | “The current tests verify the workflow; the ML score is based on a small synthetic dataset and is not production accuracy.” |

## The 15 viva questions

Answers are designed to take about 30 seconds. Paths are relative to this guide.

### 1. What village-service problem does Omniai address?

Omniai centralizes local issue reporting and makes progress visible instead of leaving reports in disconnected channels. A villager submits a report and follows its status; administrators get a filterable queue, routing category, status history, and aggregate counts. The workflow is implemented by [ComplaintService](../backend/src/main/java/com/omniai/backend/service/ComplaintService.java) and the complaint pages under [frontend/pages](../frontend/pages).

### 2. How does registration assign a villager role, and how is an administrator provisioned?

`AuthService.register` assigns `Role.VILLAGER` directly, so the public registration request cannot choose a privileged role. `AdminBootstrap` creates an administrator only from `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD` in the process environment, and skips creation if the account already exists. See [AuthService](../backend/src/main/java/com/omniai/backend/service/AuthService.java) and [AdminBootstrap](../backend/src/main/java/com/omniai/backend/config/AdminBootstrap.java).

### 3. How are passwords protected at rest?

Registration and administrator bootstrap encode passwords through Spring’s `PasswordEncoder`, configured as `BCryptPasswordEncoder`. Login compares the supplied password against the stored hash; the original password is not stored in the user entity. See [AuthService](../backend/src/main/java/com/omniai/backend/service/AuthService.java) and [SecurityConfig](../backend/src/main/java/com/omniai/backend/config/SecurityConfig.java).

### 4. How does `JwtAuthenticationFilter` authenticate a request?

The filter reads the `Authorization: Bearer ...` header, verifies and parses the signed token through `JwtService`, then takes its subject and role claim to create a Spring Security authentication with `ROLE_` authority. Invalid token claims clear the security context, so protected routes are not treated as authenticated. See [JwtAuthenticationFilter](../backend/src/main/java/com/omniai/backend/security/JwtAuthenticationFilter.java).

### 5. How does `JwtService` obtain and persist its signing key?

When `JWT_SECRET` is configured, `JwtService` decodes and validates that key. Otherwise it generates a random 256-bit key and stores it in the ignored local key file so tokens can still be verified after a restart. `issueToken` sets an eight-hour expiration. See [JwtService](../backend/src/main/java/com/omniai/backend/security/JwtService.java) and [application.properties](../backend/src/main/resources/application.properties).

### 6. Which role checks protect administrator APIs?

`SecurityConfig` requires `hasRole("ADMIN")` for `/api/admin/**`; authenticated non-admin users therefore receive a forbidden response. The JWT filter looks up the user, checks the token version, and grants the current database role as a Spring authority. A password reset increments the token version, revoking earlier JWTs. The integration workflow also verifies that a villager is denied admin statistics. See [SecurityConfig](../backend/src/main/java/com/omniai/backend/config/SecurityConfig.java), [JwtAuthenticationFilter](../backend/src/main/java/com/omniai/backend/security/JwtAuthenticationFilter.java), and [ApiWorkflowIntegrationTest](../backend/src/test/java/com/omniai/backend/controller/ApiWorkflowIntegrationTest.java).

### 7. How does the keyword classifier count matches and apply its confidence threshold?

`KeywordClassifier` normalizes text, counts matched keywords for each category, and returns `OTHER` when no category has a unique positive top score. Otherwise it computes confidence from the best and second-best scores, capped at `0.99`, and applies a `0.55` threshold. The focused classifier tests cover 35 positive, ambiguous, and no-keyword examples. See [KeywordClassifier](../backend/src/main/java/com/omniai/backend/service/KeywordClassifier.java) and [KeywordClassifierTest](../backend/src/test/java/com/omniai/backend/service/KeywordClassifierTest.java).

### 8. What does the system do when the AI service is unavailable or uncertain?

`ComplaintClassifierService` calls `/predict`. It accepts a recognized category only when confidence meets the configured threshold; an unavailable service, unusable prediction, or low confidence falls back to `KeywordClassifier`. Complaint intake can therefore continue without the Python service. See [ComplaintClassifierService](../backend/src/main/java/com/omniai/backend/service/ComplaintClassifierService.java).

### 9. How are TF-IDF and Logistic Regression used by the Python service?

`train.py` builds a scikit-learn pipeline with TF-IDF unigram/bigram features and a balanced Logistic Regression classifier. It trains the production model on the labeled corpus and saves the artifact loaded by `app/model.py`; the FastAPI endpoints expose health and prediction. See [train.py](../ai-service/train.py), [model.py](../ai-service/app/model.py), and [main.py](../ai-service/app/main.py).

### 10. How does the evaluation prevent train/test sentence overlap?

`evaluate.py` makes a stratified 80/20 split using fixed seed 42, fits only on the training partition, normalizes sentences by case-folding and retaining alphanumeric tokens, and removes any normalized test sentence found in training. In the measured run, 120 rows trained the model and all 30 test rows remained with no overlap removed. See [evaluate.py](../ai-service/evaluate.py).

### 11. Why is the 150-row evaluation not a production accuracy estimate?

The corpus is synthetic, small, and only 30 examples are held out; each category contributes five test rows. The measured accuracy was 0.5667, macro precision 0.4762, and macro recall 0.5667, which can vary substantially with a small test set and does not establish real-world performance. See [FINAL_REPORT.md](report/FINAL_REPORT.md) and [evaluate.py](../ai-service/evaluate.py).

### 12. Which complaint status transitions are allowed, and where is history recorded?

The service allows only `SUBMITTED → ASSIGNED → IN_PROGRESS → RESOLVED → CLOSED`; a skipped or otherwise invalid transition is rejected. Each accepted update records previous/new status, administrator, timestamp, and optional note in complaint history. See [ComplaintService](../backend/src/main/java/com/omniai/backend/service/ComplaintService.java), [ComplaintHistory](../backend/src/main/java/com/omniai/backend/entity/ComplaintHistory.java), and [ComplaintStatus](../backend/src/main/java/com/omniai/backend/enums/ComplaintStatus.java).

### 13. How does the API ensure that villagers can only read their own complaints?

The authenticated email is passed to the complaint service, which queries by both complaint ID and creator email for single-record access and queries the current user’s email for the list. A missing ownership match returns not found rather than exposing another resident’s complaint. See [ComplaintController](../backend/src/main/java/com/omniai/backend/controller/ComplaintController.java) and [ComplaintService](../backend/src/main/java/com/omniai/backend/service/ComplaintService.java).

### 14. Why are both H2 and MySQL profiles supported?

H2 provides an in-memory database for repeatable local tests and demos without a running database service. The default development configuration targets MySQL for persistence, but MySQL connectivity has not been verified in the measured test run; H2 is the database used for the reported results. See [application-h2.properties](../backend/src/main/resources/application-h2.properties), [application.properties](../backend/src/main/resources/application.properties), and [FINAL_REPORT.md](report/FINAL_REPORT.md).

### 15. What changes are needed before production use?

Use reviewed, representative multilingual data and evaluate the classifier on a larger independent set; verify the MySQL profile against the deployment database; and add operational monitoring, migrations, deployment hardening, and privacy/retention policies. The existing limitations are documented in [PROJECT_DOCUMENTATION.md](PROJECT_DOCUMENTATION.md).

## Five tricky follow-up questions

### Why is ML accuracy only about 57%?

The reported `0.5667` is measured on only 30 held-out examples from a small synthetic corpus. The text patterns are limited and the model has very little data per category; this is a useful baseline check, not a claim of production performance. The next step is a reviewed, larger, representative test corpus.

### Why H2 and not MySQL?

The verified tests and current demo use `dev,h2`, which is self-contained and does not require MySQL credentials or a running server. MySQL is configured for persistent use, but it was not connected and tested in this verification. The results should therefore be described as H2 results.

### How does JWT expiry work?

`JwtService.issueToken` sets expiration to eight hours after issuance. JJWT checks expiration during `parseSignedClaims`; expired tokens fail verification and are not accepted as authenticated requests. The client must sign in again to receive a new token.

### How are roles enforced?

Public authentication routes are permitted, `/api/admin/**` requires `ADMIN`, and other `/api/**` routes require authentication. The JWT filter maps the signed role claim to a Spring Security authority, and public registration always sets `VILLAGER`.

### What happens if the AI service is down?

The backend catches the AI HTTP/unusable-prediction failure and calls the keyword classifier. If that classifier finds a unique category above its confidence threshold, the complaint can still be classified and submitted; uncertain keyword text resolves to `OTHER`.

## One-page project summary

### Problem

Villagers need a clear way to report community service problems and track responses. Administrators need a shared queue to categorize, prioritize, and update reports with an audit trail.

### Solution

Omniai provides villager registration/sign-in, complaint submission and private tracking, optional AI-assisted category routing, an administrator queue with filters, controlled status transitions, history, and aggregate status/category statistics.

### Technology and modules

- **Backend:** Spring Boot 3.5, Java 17 target, Spring Web, Spring Security, JPA, validation, MySQL configuration, H2 test/demo profile, BCrypt, and JWT.
- **Frontend:** static HTML/CSS/JavaScript pages for landing, registration, login, villager dashboard, complaint submission/list, and admin dashboard.
- **AI:** FastAPI health/predict service and a scikit-learn TF-IDF + Logistic Regression pipeline; deterministic keyword fallback in Java.
- **Data and documentation:** synthetic 150-row, six-category dataset; Mermaid architecture/ER/use-case diagrams; 25 documented manual/API test scenarios.

### Verified results

The latest backend clean test run passed **46 tests with 0 failures and 0 errors**. Five integration tests cover password recovery, including code expiry, attempt limits, SMTP failure handling, password replacement, and revocation of existing JWTs. SMTP is mocked during automated tests; real delivery requires SMTP environment settings. The admin-dashboard browser verification passed its flow, and the keyword classifier’s focused set passed **35/35 examples**. The held-out ML run used a stratified 120/30 split, seed 42, with 0 overlaps removed: accuracy **0.5667**, macro precision **0.4762**, and macro recall **0.5667**. A regression test verifies that a strong keyword match is used when ML predicts `OTHER`. See [FINAL_REPORT.md](report/FINAL_REPORT.md) for the recorded evidence.

### Limitations

The ML corpus is synthetic and small, keyword matching has limited vocabulary/context, and MySQL has not been live-verified in the reported run. The project is a prototype and needs reviewed data, operational/deployment hardening, monitoring, and data-governance work before production.
