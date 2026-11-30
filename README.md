# Omniai

Omniai is a Smart Village Management System that helps residents report community issues and uses AI-assisted classification to route complaints to village service teams.

## Project structure

```text
Omniai/
├── README.md
├── .gitignore
├── backend/                         Spring Boot 3.5, Java 17, Maven REST API
│   ├── pom.xml
│   └── src/
│       ├── main/java/com/omniai/backend/
│       │   ├── config/              Security, bootstrap, and HTTP client setup
│       │   ├── controller/          Authentication, health, complaints, admin
│       │   ├── dto/                 Validated API requests and responses
│       │   ├── entity/              Users, departments, complaints, history
│       │   ├── enums/               Roles, categories, and statuses
│       │   ├── exception/           Consistent API error responses
│       │   ├── mapper/              Mapping package
│       │   ├── repository/          Spring Data JPA repositories
│       │   ├── security/            JWT token service and request filter
│       │   └── service/             Authentication, workflow, classification
│       ├── main/resources/          Profiles and database configuration
│       └── test/                    Unit and API workflow tests
├── frontend/
│   ├── index.html
│   ├── css/style.css
│   ├── js/                          API, authentication, password recovery, complaints, admin
│   └── pages/                       Auth, password recovery, villager, and admin pages
├── ai-service/
│   ├── app/                         FastAPI prediction and model loading
│   ├── data/complaints.csv          150 labeled sample complaints
│   ├── models/                      Trained classifier output
│   ├── evaluate.py                  Stratified held-out evaluation
│   ├── train.py
│   └── requirements.txt
├── docs/
│   ├── diagrams/                    Mermaid architecture, ER, and use cases
│   ├── screenshots/                 Capture checklist
│   ├── test-cases/                  25 manual and API test cases
│   └── report/                      Final verification report
└── scripts/
    ├── demo.ps1                     Local API acceptance demo
    ├── run-all.ps1                  Opens backend, frontend, and AI windows
    ├── stop-all.ps1                 Stops the recorded Omniai process trees
    ├── root-setup.ps1
    ├── reset-root-password.ps1
    └── setup-and-verify.ps1
```

## Run locally

The `dev,h2` profiles provide an isolated in-memory database for development and demos; they do not require MySQL. From the project root, `.\scripts\run-all.ps1` opens three visible PowerShell windows for the backend (8080), frontend (5500), and AI service (8000). It reads the administrator credentials from `%LOCALAPPDATA%\Omniai\admin-login.txt`, supporting `email=...` and `password=...` (or the corresponding `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD` keys). The script does not display those values. Stop only the processes recorded by the launcher with `.\scripts\stop-all.ps1`.

```powershell
# Backend (from backend/)
.\mvnw.cmd spring-boot:run "-Dspring-boot.run.profiles=dev,h2"

# Frontend (from frontend/, in a separate terminal)
py -m http.server 5500

# AI service (from ai-service/)
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe train.py
.\.venv\Scripts\python.exe evaluate.py
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Open `http://localhost:5500`. The browser frontend uses the backend at `http://localhost:8080`. Registering creates a villager account. The administrator bootstrap reads `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD` from the backend process environment and never logs them.

The AI service is optional. Configure `AI_SERVICE_URL` to use it; when it is unavailable or its confidence is below the backend threshold, complaint creation falls back to the built-in keyword classifier. The ML evaluation uses a stratified 80/20 split (seed 42) and is reported as a small synthetic dataset; it is not evidence of production accuracy.

## Password recovery

The login page links to a three-step recovery flow: request an email code, verify the 6-digit OTP, then set a new password. Configure an SMTP provider in the backend process environment before using email delivery:

```powershell
$env:SMTP_HOST = "smtp.example.com"
$env:SMTP_PORT = "587"
$env:SMTP_USERNAME = "your-smtp-user"
$env:SMTP_PASSWORD = "<provider app password>"
$env:SMTP_AUTH = "true"
$env:SMTP_STARTTLS = "true"
$env:SMTP_FROM = "no-reply@example.com"
```

Keep the SMTP password in a secret manager or process environment; do not commit it, put it in frontend files, or print it. Start the backend with the same environment variables. OTPs expire after 5 minutes, resend is limited to once every 60 seconds, email sends are limited to 5 per account per hour, and verification allows 5 incorrect attempts. OTPs are BCrypt-hashed in the `password_reset` table and are sent only by email; they are not returned by the API or logged. A verified OTP grants a short-lived reset token, stored in the browser's session storage and hashed in the database. Resetting the password increments the user's token version and invalidates their existing JWTs. Password changes require 8–72 characters with uppercase, lowercase, a number, and a special character.

The API endpoints are `POST /api/auth/password-reset/request`, `/resend`, `/verify`, and `/complete`. `.\mvnw.cmd clean test` tests the full reset/login path using a mocked SMTP sender; it does not deliver email. A real reset requires working SMTP settings.

## Database profiles

Use the H2 profile for demos and tests. To use MySQL, first configure the local database and the ignored `backend\src\main\resources\application-local.properties` with the project setup procedure; do not commit that file. Then run the demo with:

```powershell
.\scripts\demo.ps1 -DatabaseProfile MySQL
```

This selects Spring profiles `dev,local`; the default demo profile is `dev,h2`. MySQL mode requires a running local MySQL service, the `smartvillage_db` database, and a valid `omniai_user` password. Do not put database credentials in source files or logs.

## Security

Passwords are stored as BCrypt hashes. Administrator credentials and MySQL credentials are supplied locally and ignored by Git. JWT signing uses the Base64 `JWT_SECRET` environment variable when configured; otherwise a random 256-bit key is created in `backend\.local\jwt-secret.key`, with access restricted to the current account. The generated key persists across backend restarts and is ignored by Git. Tokens and credentials must never be copied into logs, screenshots, or commits.

## Verify

```powershell
# Backend unit and HTTP workflow tests (from backend/)
.\mvnw.cmd clean test

# End-to-end demo with H2 (from the project root)
.\scripts\demo.ps1

# End-to-end demo with MySQL (after local MySQL setup)
.\scripts\demo.ps1 -DatabaseProfile MySQL

# Stratified held-out ML evaluation (from ai-service/)
.\.venv\Scripts\python.exe evaluate.py
```

See [docs/PROJECT_DOCUMENTATION.md](docs/PROJECT_DOCUMENTATION.md) for architecture, module details, API routes, test cases, MySQL setup, limitations, and viva questions. Presentation materials are in [docs/VIVA_GUIDE.md](docs/VIVA_GUIDE.md) and [docs/screenshots/SCREENSHOT_GUIDE.md](docs/screenshots/SCREENSHOT_GUIDE.md).
