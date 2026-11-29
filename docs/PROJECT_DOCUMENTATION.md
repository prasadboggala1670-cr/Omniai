# Omniai project documentation

## Abstract

Omniai is a web-based village service management system for submitting and tracking community complaints. Villagers authenticate with a token-based account, submit a description of a local issue, and receive a suggested service category and department. Administrators review reports, filter the queue, update complaint status through an audited workflow, and view category and status statistics. A separate machine-learning service provides TF-IDF and Logistic Regression predictions; the backend retains a keyword classifier fallback so complaint intake remains available when the model service is unavailable.

## Problem statement

Residents often have no consistent way to report local service problems or discover whether a report has been acknowledged. Village staff may receive issues through disconnected channels, making prioritization, routing, and progress tracking difficult. Omniai centralizes complaint intake, makes updates visible to the reporter, and gives administrators a searchable, measurable work queue.

## Architecture

The browser frontend calls the Spring Boot REST API. The API validates requests, authenticates JWTs, stores village data through Spring Data JPA, and optionally calls the Python classifier. MySQL is used for persistent deployments; the `h2` profile supports isolated local demos and tests.

See [diagrams/architecture.mmd](diagrams/architecture.mmd), [diagrams/er.mmd](diagrams/er.mmd), and [diagrams/use-case.mmd](diagrams/use-case.mmd) for Mermaid source diagrams.

## Modules

| Module | Responsibility |
|---|---|
| Backend configuration | Datasource profiles, CORS, password encoding, service clients, and startup bootstrap |
| Authentication | Villager registration, administrator bootstrap from environment, BCrypt hashes, and signed JWTs |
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

The backend first calls the optional AI service. Predictions below the configured `app.classifier.confidence-threshold` (default `0.55`) or unavailable/unusable responses fall back to keyword classification. The sample corpus contains 150 labeled records (25 per category). `ai-service/test_model.py` evaluates 30 separate representative examples after training.

## Database and security

The default `dev` profile targets MySQL. Use the `h2` profile alongside `dev` for a disposable in-memory database. Passwords are stored as BCrypt hashes. Admin bootstrap credentials are read from `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD`; no default admin or hard-coded password exists. `JWT_SECRET` may provide a Base64-encoded key; otherwise, the backend generates a random 256-bit signing key at process startup. Do not put credentials in source control or logs.

## Test cases

The backend test suite includes classifier examples, JWT behavior, and a live HTTP integration workflow covering villager registration/login, complaint submission and retrieval, admin status change, and denial of a villager's access to admin endpoints. The 25 manual and API scenarios are listed in [test-cases/TEST_CASES.md](test-cases/TEST_CASES.md).

## Screenshot checklist

Capture the screens listed in [screenshots/CHECKLIST.md](screenshots/CHECKLIST.md) using only synthetic demo data. Do not include real resident information, access tokens, passwords, or other credentials in screenshots.

## Conclusion

Omniai provides a single workflow for reporting community issues, assigning them to service categories, and tracking administrative progress. The role-protected API and status history support accountability, while the H2 profile makes local demos repeatable without a configured database.

## Future scope

- Add email or SMS notifications when status changes.
- Add pagination and server-side sorting for large complaint queues.
- Add geospatial locations and map-based service-area views.
- Add model monitoring, a reviewed training-data pipeline, and periodic evaluation.
- Add multilingual complaint entry and accessibility/usability testing with village residents.
- Add production deployment guidance, managed secrets, database migrations, and operational monitoring.

## Viva questions

1. What problem does Omniai solve for villagers and administrators?
2. Why are complaints assigned to categories and departments?
3. How does a villager authenticate to the REST API?
4. Why are passwords hashed with BCrypt?
5. How is an administrator account created without public registration?
6. Where is the JWT signing key obtained?
7. What happens to tokens when the generated signing key changes?
8. How does the complaint status transition validation work?
9. Why is complaint history stored separately?
10. How does the system prevent a villager from reading another villager's complaint?
11. What filters can administrators use?
12. What metrics are returned by the statistics endpoint?
13. How does the keyword classifier assign a category?
14. What are TF-IDF features?
15. Why is Logistic Regression suitable as a baseline text classifier?
16. How does the backend handle an unavailable AI service?
17. What does the confidence threshold control?
18. Why is H2 useful for local development and tests?
19. How does the application validate incoming request data?
20. What is the role of Spring Data JPA repositories?
21. How does the frontend avoid rendering complaint text as HTML?
22. Which API endpoints require the administrator role?
23. What does the API integration test verify?
24. Which risks remain before a production deployment?
25. How could the classifier be improved using reviewed village-specific data?
