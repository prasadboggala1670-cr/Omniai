# Omniai test cases

| ID | Scenario | Steps / input | Expected result |
|---|---|---|---|
| TC-01 | Health endpoint | `GET /api/health` | HTTP 200 and healthy response |
| TC-02 | Register villager | Valid name, email, password | HTTP 201; role is `VILLAGER` |
| TC-03 | Reject blank registration name | Submit empty name | HTTP 400 validation response |
| TC-04 | Reject malformed registration email | Submit invalid email | HTTP 400 validation response |
| TC-05 | Reject short registration password | Submit fewer than eight characters | HTTP 400 validation response |
| TC-06 | Reject duplicate email | Register the same email twice | Second response is HTTP 409 |
| TC-07 | Villager login | Login with valid registered account | HTTP 200 and bearer token |
| TC-08 | Reject incorrect login | Use an incorrect password | HTTP 401 without account disclosure |
| TC-09 | Require authentication | Call `/api/complaints/my` without token | HTTP 401 |
| TC-10 | Submit water complaint | Submit a pipe leak description | HTTP 201 and `WATER` classification |
| TC-11 | Submit electricity complaint | Submit a power outage description | HTTP 201 and `ELECTRICITY` classification |
| TC-12 | Submit road complaint | Submit a pothole description | HTTP 201 and `ROADS` classification |
| TC-13 | Submit sanitation complaint | Submit a garbage collection issue | HTTP 201 and `SANITATION` classification |
| TC-14 | Submit health complaint | Submit a clinic or medicine issue | HTTP 201 and `HEALTH` classification |
| TC-15 | Reject blank complaint | Submit an empty description | HTTP 400 validation response |
| TC-16 | List own complaints | Call `/api/complaints/my` as villager | HTTP 200; only the caller's complaints appear |
| TC-17 | Read owned complaint | Request own complaint ID | HTTP 200 with complaint details |
| TC-18 | Prevent cross-villager read | Request another user's complaint ID | HTTP 404 |
| TC-19 | Protect admin queue | Call `/api/admin/complaints` as villager | HTTP 403 |
| TC-20 | Filter admin queue by status | Admin requests `status=SUBMITTED` | Only submitted complaints appear |
| TC-21 | Filter admin queue by category | Admin requests `category=WATER` | Only water complaints appear |
| TC-22 | Update complaint status | Admin advances submitted report to assigned | HTTP 200 and status history recorded |
| TC-23 | Reject invalid status transition | Admin jumps from submitted to resolved | HTTP 400; status remains unchanged |
| TC-24 | View admin statistics | Admin calls `/api/admin/stats` | HTTP 200 with total, status, and category counts |
| TC-25 | Classifier fallback | Stop AI service and submit a clear complaint | Submission succeeds using keyword classification |
