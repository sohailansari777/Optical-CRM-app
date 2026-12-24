# OptiManager — Optical Shop Management System

**OptiManager** is a full-stack, multi-tenant optical shop management application built with **Flutter (Web/Mobile/Desktop)** and **Node.js (Express + MongoDB)**.

It covers customer CRM, OD/OS prescriptions, POS billing, dual invoice templates (with and without lens power), dynamic Excel-style lens spreadsheets, frame inventory, role-based staff management with email OTP verification, and a low-token **Gemini AI Assistant** grounded in live shop data.

> **Complete Step-by-Step Setup & Client Handover Guidebook:** See [`SETUP_GUIDE.md`](SETUP_GUIDE.md)

---

## Features

- **Role-Based Authentication & Access Control**:
  - **Owner**: Signs in with **Google OAuth 2.0** (full shop, settings, financial, and staff control).
  - **Manager / Staff**: Sign in with **Email & Password** created by the Owner/Manager inside **Staff Roles** (public registration UI is disabled).
  - **Forgot Password**: 6-digit OTP reset flow via **Brevo API**, **Resend API**, or **Gmail SMTP**.
  - **Staff Email Verification (Option A)**: DNS MX domain check + 6-digit email OTP verification required before creating a Staff/Manager account.
- **Dashboard & Analytics**:
  - Real-time KPIs, `Revenue | Customers` toggle, Indian compact axis formatting (`K`/`L`/`Cr`), tested up to 10,000+ customers/orders.
- **Customers & Prescriptions**:
  - Customer directory, search, archive/restore (preserves financial history), and full OD/OS eye prescription history (`SPH`, `CYL`, `AXIS`, `ADD`, `PD`).
- **POS Sales, Payments & Cancellations**:
  - Real-time billing calculations (`Asia/Kolkata` timezone), partial/advance payments, balance tracking, order cancellations with refund/loss tracking.
- **Dual Invoice Templates (PDF / Print / WhatsApp Share)**:
  - **Detailed Invoice – With Lens Power**: Includes full OD/OS optical prescription table.
  - **Customer Invoice – Without Lens Power**: Identical visual layout with the prescription section removed.
- **Frames Inventory & Dynamic Lens Spreadsheet**:
  - Frame SKU management, low-stock alerts, stock logs, and customizable Excel-style lens boxes.
- **AI Assistant (Gemini Free Tier + Low Token Mode)**:
  - Answers live business questions (`today's sales`, `pending dues`, `low stock`, `cancelled orders`, `customer Rx`) plus general optical questions.
  - Uses compact aggregated summaries and intent-specific micro-slices (max 5–8 rows) to minimize token consumption.
  - Supports both a **server fallback key** (`GEMINI_API_KEY` in `backend/.env`) and a **shop-specific encrypted API key** saved in **Shop Settings -> 5. AI ASSISTANT (GEMINI API)**.
  - Staff chats automatically exclude Owner/Manager financial totals.
  - Default model: `gemini-3.5-flash-lite` (supports `gemini-3.5-flash`, `gemini-3.0-flash`, `gemini-2.5-flash-lite`).

---

## Project Structure

```text
OpticalShop/
├── backend/                     # Node.js 22 + Express + MongoDB REST API
│   ├── src/
│   │   ├── config/              # env, database, cors, logger, firebase, google-oauth
│   │   ├── middlewares/         # authenticate, authorize, validate, rate limit, turnstile
│   │   ├── modules/
│   │   │   ├── ai/              # Low-token Gemini AI assistant & encrypted shop config
│   │   │   ├── auth/            # Login, Google OAuth, refresh, logout, forgot-password
│   │   │   ├── customers/       # Customer CRM & prescription history
│   │   │   ├── dashboard/       # Aggregated metrics & charts
│   │   │   ├── inventory/       # Frame catalog & stock alerts
│   │   │   ├── lenses/          # Dynamic spreadsheet lens sections
│   │   │   ├── orders/          # POS sales, payments, cancellations, refunds
│   │   │   ├── sessions/        # Rotating refresh token sessions
│   │   │   ├── setup/           # Initial owner setup
│   │   │   ├── shops/           # Shop profile, branding/logo, settings, aiConfig
│   │   │   └── users/           # Team management, DNS MX & email OTP verification
│   │   ├── utils/               # mailer (Brevo/Resend/SMTP), email-domain (MX), secret-cipher
│   │   ├── app.js
│   │   └── server.js
│   ├── tests/integration/       # Vitest + Supertest + MongoMemoryServer suite
│   ├── Dockerfile               # Production Docker build (NODE_ENV=production)
│   ├── .dockerignore
│   ├── .env.example
│   └── .env.production.example
├── optical_shop/                # Flutter app (Riverpod + Material 3)
│   ├── lib/
│   │   ├── app/                 # AppShell, router, AuthGuard
│   │   ├── core/                # config, network ApiClient, theme, services
│   │   ├── data/models/         # User, Shop, Customer, Order, Frame, Lens models
│   │   ├── features/            # ai_assistant, auth, customers, dashboard, frames,
│   │   │                        # inventory, invoices, lenses, marketing, pos_sales,
│   │   │                        # reports, sales, settings, staff
│   │   ├── providers/           # Riverpod state management
│   │   └── widgets/             # Sidebar, TopHeader, shared UI components
│   ├── test/                    # Flutter unit & widget tests
│   └── web/                     # index.html, manifest.json
├── cloudflare-auth-worker/      # Optional Cloudflare Auth Worker
├── render.yaml                  # Render.com backend deployment blueprint
└── .gitignore
```

---

## Prerequisites

- **Node.js 22+** and **npm**
- **Flutter SDK** (3.x+)
- **MongoDB** (local `mongodb://127.0.0.1:27017` or free **MongoDB Atlas M0**)
- **Google Cloud OAuth 2.0 Web Client ID** (for Owner Google Sign-In)
- Optional: **Brevo API key** (free 300 emails/day, no domain needed), **Resend API key** (with verified domain), or **Gmail App Password** (for real OTP emails)
- Optional: **Google AI Studio Gemini API Key** (free tier, for AI Assistant)

---

## Local Development Setup

### 1. Configure & Start Backend

```powershell
Set-Location -Path "backend"
Copy-Item .env.example .env
# Edit backend/.env with your MONGODB_URI, secrets, Google Client ID, and optional Resend/SMTP/Gemini keys
npm install
npm run dev
```

Verify backend is running:
- Health: `http://localhost:5000/api/v1/health`
- Readiness: `http://localhost:5000/api/v1/ready`

*(Note: When running locally without `BREVO_API_KEY`, `RESEND_API_KEY`, or `SMTP_*`, OTP codes are printed as `[DEV ONLY] ... devOtp` in the backend console log.)*

### 2. Run Flutter Frontend

In a second terminal:

```powershell
Set-Location -Path "optical_shop"
flutter pub get
flutter run -d chrome `
  --dart-define=API_BASE_URL=http://localhost:5000/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<YOUR-WEB-CLIENT-ID>
```

Or build and serve the static web bundle:

```powershell
Set-Location -Path "optical_shop"
flutter build web --no-wasm-dry-run
npx serve -s build/web -l 3000
```

Open `http://localhost:3000` in your browser.

---

## Environment Variables (`backend/.env`)

See [`backend/.env.example`](backend/.env.example) and [`backend/.env.production.example`](backend/.env.production.example).

| Variable | Required | Purpose |
|---|---|---|
| `NODE_ENV` | Yes | `development` locally, `production` when live |
| `PORT` | Yes | API port (default `5000`) |
| `MONGODB_URI` | Yes | MongoDB connection string (use a separate prod DB name) |
| `JWT_ACCESS_SECRET` | Yes | Random secret (min 32 chars) for JWT signing & AI key encryption |
| `SETUP_SECRET` | Yes | Random secret (min 16 chars) for initial setup endpoint |
| `CORS_ORIGINS` | Yes | Comma-separated frontend URLs (exact HTTPS domain in prod, no `*`) |
| `GOOGLE_CLIENT_ID` | For Google login | Must match Flutter `GOOGLE_CLIENT_ID` & `web/index.html` |
| `GOOGLE_CLIENT_SECRET` | Optional | Direct Google OAuth server secret |
| `BREVO_API_KEY` | Recommended | Brevo HTTPS REST API key (`xkeysib-...`, NOT `xsmtpsib-...`) — free 300 emails/day, no domain needed (priority 1) |
| `BREVO_FROM` | With Brevo | Verified Brevo sender (e.g. `OptiManager <your-gmail@gmail.com>`) |
| `RESEND_API_KEY` | Alternative | Resend HTTPS API key for OTP emails (priority 2, requires verified custom domain) |
| `RESEND_FROM` | With Resend | Verified sender (e.g. `OptiManager <noreply@yourdomain.com>`) |
| `SMTP_HOST` / `SMTP_PORT` | Alternative | e.g. `smtp.gmail.com` / `465` (priority 3) |
| `SMTP_USER` / `SMTP_APP_PASSWORD` | Alternative | Gmail address + 16-char App Password (works without custom domain) |
| `SMTP_FROM` | Optional | Sender display name/address for SMTP |
| `GEMINI_API_KEY` | Optional | Default free-tier Gemini key (fallback if shop has no key in Settings) |
| `GEMINI_MODEL` | Optional | Default `gemini-3.5-flash-lite` |
| `TURNSTILE_SECRET_KEY` | Optional | Cloudflare Turnstile secret key |

---

## Free Production Deployment Guide

Recommended **₹0 Free Stack**: **MongoDB Atlas** + **Render.com** (Backend) + **Cloudflare Workers Static Assets** (Frontend) + **Brevo** (OTP Emails). For the full guidebook (including troubleshooting and client handover checklist), see [`SETUP_GUIDE.md`](SETUP_GUIDE.md).

### Step 1: Push to a Private GitHub Repository
Initialize git inside `OpticalShop/` (verify `.env` and service account JSONs are ignored before committing):

```powershell
git init -b main
git status
git add .
git commit -m "Initial production-ready commit"
git remote add origin https://github.com/<your-username>/<your-private-repo>.git
git push -u origin main
```

### Step 2: Deploy Backend on Render.com (Free)
1. Sign in to **Render.com** -> **New -> Web Service** (or **Blueprint** using [`render.yaml`](render.yaml)).
2. Select your private GitHub repository:
   - **Root Directory:** `backend`
   - **Runtime:** `Docker` (`Dockerfile` sets `NODE_ENV=production`)
   - **Health Check Path:** `/api/v1/health`
3. Fill in environment variables (`MONGODB_URI`, `CORS_ORIGINS`, `GOOGLE_CLIENT_ID`, `BREVO_API_KEY` / `BREVO_FROM` [recommended], or `RESEND_*` / `SMTP_*`, `GEMINI_API_KEY`, etc.).
   - In **MongoDB Atlas -> Network Access**, allow `0.0.0.0/0` so Render can connect.
   - *Tip:* If Render/Alpine ever throws `querySrv ENOTFOUND`, use Atlas's standard non-SRV `mongodb://` replica-set connection string.
4. Copy your live backend HTTPS URL (e.g., `https://optimanager-api-dvhy.onrender.com`).

### Step 3: Build & Deploy Frontend on Cloudflare Workers Static Assets (Free)
Build the release web bundle pointing to your live backend URL:

```powershell
Set-Location -Path "optical_shop"
flutter build web --release --no-wasm-dry-run `
  --dart-define=API_BASE_URL=https://optimanager-api-dvhy.onrender.com/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<YOUR-WEB-CLIENT-ID>
```

Deploy `optical_shop/build/web` from the **repo root (`OpticalShop/`)** using Wrangler:

```powershell
npx wrangler login
npx wrangler deploy --assets=optical_shop/build/web --name=optimanager --compatibility-date=2026-12-01
```

Then enable the **`workers.dev`** toggle in **Cloudflare Dashboard -> Workers & Pages -> `optimanager` -> `Domains`** (gives you `https://<worker>.workers.dev`).

*(Note: Do **not** include a `/* /index.html 200` `_redirects` file for Cloudflare Workers Static Assets — Cloudflare rejects it with error `100324`.)*

### Step 4: Finalize Google OAuth & CORS
1. **Render Env Vars**: Set `CORS_ORIGINS` to your exact Cloudflare / custom HTTPS domain (remove `*` and `localhost`), then redeploy.
2. **Google Cloud Console -> APIs & Services -> Credentials -> Web Client -> Authorized JavaScript origins**: Add your live frontend HTTPS URL.
3. **OAuth consent screen**: Switch publishing status to **In production** so all shop owners can sign in.

### Step 5: Email OTP & Production Logo Notes
- **Brevo (`BREVO_API_KEY`)**: Works on Render Free tier with **no custom domain** (300 emails/day free). Use an **API key (`xkeysib-...`)** with Transactional Email send permission (not an `xsmtpsib-...` SMTP key), and verify your sender Gmail at `app.brevo.com/senders/list`.
- **Resend (`onboarding@resend.dev`)**: Only delivers to your own Resend account email until you verify a custom domain at `resend.com/domains` and update `RESEND_FROM`.
- **Gmail SMTP App Password**: Works locally without a custom domain (Render Free may block outbound SMTP ports).
- **Shop Logos in Production**: When `NODE_ENV=production`, uploaded logos are persisted directly in MongoDB as validated base64 `data:` URIs so they survive Render restarts and avoid container permission (`EACCES`) errors.

---

## Testing & Verification

Run backend and Flutter checks separately to avoid CPU contention:

```powershell
# Backend integration suite (Vitest + MongoMemoryServer)
Set-Location -Path "backend"
npm test

# Flutter static analysis & full test suite
Set-Location -Path "optical_shop"
flutter analyze
flutter test -j 2
```

---

## Security Checklist Before Going Live

- Rotate any API keys or secrets previously shared in chats or local files.
- Never commit `backend/.env`, `backend/secrets/`, `client_secret*.json`, or `*-firebase-adminsdk-*.json`.
- Use a dedicated production MongoDB database (e.g., `optimanager_prod`), not `opt_manager_dev`.
- Set exact HTTPS origin(s) in `CORS_ORIGINS` (no wildcard `*`).
- Notice Firebase Frontend ([`optical_shop/lib/firebase_options.dart`](optical_shop/lib/firebase_options.dart)) uses placeholder keys by default; web login already runs on **Direct Google OAuth 2.0** without requiring Firebase Auth. If you enable Firebase Auth later, run `flutterfire configure`.
