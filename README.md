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
│   ├── js/                          API, authentication, complaints, admin
│   └── pages/                       Register, login, villager, and admin pages
├── ai-service/
│   ├── app/                         FastAPI prediction and model loading
│   ├── data/complaints.csv          150 labeled sample complaints
│   ├── models/                      Trained classifier output
│   ├── train.py
│   └── requirements.txt
├── docs/
│   ├── diagrams/                    Mermaid architecture, ER, and use cases
│   ├── screenshots/                 Capture checklist
│   ├── test-cases/                  25 manual and API test cases
│   └── report/                      Final verification report
└── scripts/
    ├── demo.ps1                     Local API acceptance demo
    ├── root-setup.ps1
    ├── reset-root-password.ps1
    └── setup-and-verify.ps1
```

## Run locally

The `dev,h2` profiles provide an isolated in-memory database for development and demos; they do not require MySQL.

```powershell
# Backend (from backend/)
.\mvnw.cmd spring-boot:run "-Dspring-boot.run.profiles=dev,h2"

# Frontend (from frontend/, in a separate terminal)
py -m http.server 5500

# AI service (from ai-service/)
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe train.py
.\.venv\Scripts\python.exe test_model.py
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Open `http://localhost:5500`. The browser frontend uses the backend at `http://localhost:8080`. Registering creates a villager account. For an administrator, set `OMNIAI_ADMIN_EMAIL` and `OMNIAI_ADMIN_PASSWORD` in the backend process environment before startup; the bootstrapper creates an admin only when both values are present and never logs them. The backend generates a random JWT signing key at startup unless `JWT_SECRET` is configured, so generated tokens become invalid after a restart.

The AI service is optional. Configure `AI_SERVICE_URL` to use it; when it is unavailable or its confidence is below the backend threshold, complaint creation falls back to the built-in keyword classifier.

## Verify

```powershell
# Backend unit and HTTP workflow tests (from backend/)
.\mvnw.cmd clean test

# End-to-end local API demo (from the project root)
.\scripts\demo.ps1
```

See [docs/PROJECT_DOCUMENTATION.md](docs/PROJECT_DOCUMENTATION.md) for the architecture, modules, API details, test cases, and viva questions.
