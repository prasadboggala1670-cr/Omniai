# Omniai screenshot guide

Use the local app at `http://localhost:5500` and only synthetic demo data. Follow the sequence so each screen builds on the previous step. The example account below is fictitious; enter a private demo password when required, but never include it in a screenshot.

| No. | Page URL | Exact test data to type | What must be visible |
|---:|---|---|---|
| 1 | `http://localhost:5500/` | Nothing | Omniai landing page, the “Create an account” action, and sign-in link. |
| 2 | `http://localhost:5500/pages/register.html` | Name: `Demo Villager`; email: `villager.demo@example.test`; leave the password field empty for capture. | Registration form with only the synthetic name and email entered. Capture before entering a password or submitting. |
| 3 | `http://localhost:5500/pages/login.html` | Email: `villager.demo@example.test`; leave the password field empty for capture. | Sign-in form and the synthetic account email. Capture before entering a password or submitting. |
| 4 | `http://localhost:5500/pages/villager-dashboard.html` | No additional form data. Sign in with the synthetic villager account created in step 2. | Villager dashboard, “Submit a complaint” action, and recent complaint section. Use synthetic data only. |
| 5 | `http://localhost:5500/pages/submit-complaint.html` | Title: `Water pipe leak near school`; description: `water pipe leaking near the school` | Complaint form with the exact synthetic complaint entered, before submission. |
| 6 | `http://localhost:5500/pages/my-complaints.html` | No additional data. Submit the complaint from step 5 first. | The new complaint, its `WATER` category, and initial `SUBMITTED` status. |
| 7 | `http://localhost:5500/pages/admin-dashboard.html` | Sign in with the locally provisioned administrator; select category `WATER` and leave other filters blank. | Admin dashboard charts and the synthetic school water-pipe complaint in the queue. Do not show credentials or the admin credential file. |
| 8 | `http://localhost:5500/pages/admin-dashboard.html` | Select next status `ASSIGNED`; note: `Assigned to water team for inspection.` | Complaint card with the update controls and the synthetic note entered, before clicking **Update**. |
| 9 | `http://localhost:5500/pages/admin-dashboard.html` | Click **Update**. No more data. | Updated complaint card with `ASSIGNED` status and refreshed status/category statistics. |
| 10 | `http://localhost:5500/pages/my-complaints.html` | Sign out as admin, sign in as `villager.demo@example.test`, and open My complaints. | The same synthetic complaint displaying `ASSIGNED`. |
| 11 (optional) | `http://localhost:8000/health` | Nothing | AI health response only. Do not include environment values, server logs, or configuration. |

## Never include

- Passwords, whether typed, stored, autofilled, or visible in a field.
- JWTs, bearer authorization headers, cookies, or any browser storage.
- `%LOCALAPPDATA%\Omniai\admin-login.txt`, its contents, or a terminal/editor showing it.
- Real names, email addresses, phone numbers, addresses, or other resident information.
- Secret files, environment variables, developer tools, request headers, or logs containing credentials.

Before sharing, inspect every image at full size and remove or retake any image containing sensitive data. Use the companion [screenshot checklist](CHECKLIST.md) as the completion checklist.
