# OptiManager — Complete Setup Guidebook

A step-by-step handbook to deploy, configure, and hand over **OptiManager (Optical Shop CRM)** using a **\$0 free stack** (MongoDB Atlas + Render + Cloudflare Workers + Brevo + Google OAuth + Gemini Free Tier).

> [!TIP]
> **No real secrets are included in this guide.** Replace placeholders like `<YOUR_...>` with your own values. Never commit `.env` files, Firebase service accounts, or OAuth JSON files to GitHub.

---

## Architecture Overview

```mermaid
flowchart LR
    Owner["Owner (Google OAuth)"] --> Web["Flutter Web App\n(Cloudflare Workers)"]
    Staff["Manager / Staff\n(Email + Password)"] --> Web
    Web --> API["Node.js + Express API\n(Render Docker Free)"]
    API --> DB[("MongoDB Atlas\n(optimanager_prod)")]
    API --> Brevo["Brevo REST API\n(6-digit OTP Emails)"]
    API --> Google["Google OAuth 2.0\n(Token Verification)"]
    API --> Gemini["Google Gemini API\n(AI Assistant)"]
```

---

## Part 1: Accounts Checklist (All Free Tiers)

| Service | Purpose | Link |
|---|---|---|
| **GitHub** | Private repo for backend code & Render auto-deploy | https://github.com |
| **MongoDB Atlas (M0)** | Cloud database (`optimanager_prod`) | https://www.mongodb.com/atlas |
| **Google Cloud Console** | Owner Google OAuth 2.0 Web Client ID | https://console.cloud.google.com |
| **Brevo (Free)** | 300 OTP emails/day, **no custom domain needed** | https://app.brevo.com |
| **Render.com (Free)** | Hosts Node.js Docker backend API | https://render.com |
| **Cloudflare (Free)** | Hosts Flutter Web app (`*.workers.dev`) | https://dash.cloudflare.com |
| **Google AI Studio (Optional)** | Free-tier Gemini API key for AI Assistant | https://aistudio.google.com |

---

## Part 2: Database Setup (MongoDB Atlas)

1. Create a free **M0 Cluster** in MongoDB Atlas.
2. **Database Access** → Add a database user (save the username & password; avoid special characters like `@` or `/` in passwords, or URL-encode them).
3. **Network Access** → **Add IP Address** → **Allow Access From Anywhere (`0.0.0.0/0`)** so Render can connect.
4. Click **Connect → Drivers** and copy your connection string. Set the database name to `optimanager_prod` (do not reuse a dev DB).
   - Standard format:
     ```text
     mongodb+srv://<DB_USER>:<DB_PASS>@<CLUSTER_HOST>/optimanager_prod?retryWrites=true&w=majority
     ```

> [!WARNING]
> **If Render logs show `querySrv ENOTFOUND`:** Switch to Atlas's **standard non-SRV connection string** (`mongodb://<DB_USER>:<DB_PASS>@<SHARD_1>:27017,<SHARD_2>:27017,<SHARD_3>:27017/optimanager_prod?ssl=true&replicaSet=<REPLICA_SET>&authSource=admin&retryWrites=true&w=majority`).

---

## Part 3: Google OAuth 2.0 Setup (Owner Login)

1. Open **Google Cloud Console** → create or select a project.
2. **APIs & Services → OAuth consent screen**:
   - Configure app name (e.g., `OptiManager`) and support email.
   - Switch **Publishing status** to **In production** so any shop owner can sign in.
3. **APIs & Services → Credentials → Create Credentials → OAuth client ID**:
   - Application type: **Web application**
   - **Authorized JavaScript origins** — add:
     - `http://localhost:3000` (for local testing)
     - `https://<your-worker>.<your-subdomain>.workers.dev` (your live Cloudflare URL — add after Part 6)
4. Copy the **Client ID** (`*.apps.googleusercontent.com`) and optional **Client Secret**.

> [!NOTE]
> The exact same `GOOGLE_CLIENT_ID` must be used in **both** Render backend env vars and Flutter's `--dart-define=GOOGLE_CLIENT_ID=...` build flag.

---

## Part 4: Email OTP Setup (Brevo — No Domain Required)

Brevo sends 6-digit OTPs for **Staff Email Verification** and **Forgot Password** over HTTPS (works on Render Free tier where SMTP ports are blocked).

### Step 4.1: Verify ONE Sender Email (One-Time Only)
1. Open `https://app.brevo.com/senders/list`.
2. **Do NOT open the Domains tab.** Go to **Senders → Add a sender**:
   - **From Name:** `OptiManager`
   - **From Email:** `<your-gmail@gmail.com>` (e.g., your shop/admin Gmail)
3. Open that Gmail inbox and click the Brevo verification link/code until Brevo shows a green **Verified** badge.

> [!IMPORTANT]
> You only verify the **sender** email once. **Staff / Manager emails do NOT need to be added to Brevo** — any recipient (`gmail`, `outlook`, `yahoo`, etc.) works automatically after the sender is verified.

### Step 4.2: Generate REST API Key (NOT SMTP Key)
1. Open `https://app.brevo.com/settings/keys/api`.
2. Click **Generate a new API key**.
3. Give it a name (e.g., `OptiManager Production`) and enable **Transactional emails** send permission (`transactional.email`).
4. Copy the key — it **must start with `xkeysib-`** (do **not** use an `xsmtpsib-` SMTP key).

### Step 4.3: Allow Render's IP
1. Open `https://app.brevo.com/security/authorised_ips`.
2. **Recommended for Render:** Deactivate/disable IP blocking (because Render free-tier outbound IPs can rotate).
   - *Alternative:* Add the exact IP shown in Brevo's error message.

---

## Part 5: Backend Deployment (Render.com Free Docker)

1. Push your repository to a **private GitHub repo** (confirm `backend/.env` and `backend/secrets/` are git-ignored).
2. On **Render.com** → **New → Web Service** (or **Blueprint** using [`render.yaml`](render.yaml)):
   - **Root Directory:** `backend`
   - **Runtime:** `Docker` (uses [`backend/Dockerfile`](backend/Dockerfile))
   - **Plan:** `Free`
   - **Health Check Path:** `/api/v1/health`
   - **Auto-Deploy:** `On`
3. Add Environment Variables in **Render → Environment** (double-check exact spelling!):

| Variable | Value / Notes | Required |
|---|---|---|
| `NODE_ENV` | `production` | Yes |
| `PORT` | `5000` | Yes |
| `LOG_LEVEL` | `info` | Yes |
| `ACCESS_TOKEN_MINUTES` | `15` | Yes |
| `REFRESH_TOKEN_DAYS` | `7` (or `30`) | Yes |
| `JWT_ACCESS_SECRET` | Random string, **min 32 chars** (also encrypts AI keys) | Yes |
| `SETUP_SECRET` | Random string, **min 16 chars** | Yes |
| `MONGODB_URI` | Your Atlas `optimanager_prod` connection string | Yes |
| `CORS_ORIGINS` | Exact frontend URL, e.g. `https://<worker>.workers.dev` (no `*`, no trailing `/`) | Yes |
| `GOOGLE_CLIENT_ID` | Same Web Client ID from Part 3 | Yes |
| `GOOGLE_CLIENT_SECRET` | Optional direct OAuth secret | Optional |
| `BREVO_API_KEY` | Starts with `xkeysib-...` (**spelling: `BREVO_`, NOT `BRAVO_`**) | Yes (for OTP) |
| `BREVO_FROM` | `OptiManager <your-verified-gmail@gmail.com>` | Yes (for OTP) |
| `GEMINI_API_KEY` | Free-tier key from Google AI Studio (server fallback) | Optional |
| `GEMINI_MODEL` | `gemini-3.5-flash-lite` | Optional |
| `TURNSTILE_SECRET_KEY` | Cloudflare Turnstile secret key | Optional |

4. Deploy and wait for the green **Live** badge.
5. Verify your API URL:
   - `https://<your-render-service>.onrender.com/api/v1/health` → `status: "UP"`
   - `https://<your-render-service>.onrender.com/api/v1/ready` → `database: "UP"`

> [!NOTE]
> Free Render services sleep after inactivity; the first request after sleep can take ~30–50 seconds. Subsequent requests are fast.

---

## Part 6: Frontend Deployment (Cloudflare Workers Static Assets)

### Step 6.1: Build Flutter Web Release Bundle
From `optical_shop/` (Windows PowerShell):

```powershell
Set-Location -Path "optical_shop"
flutter pub get
flutter build web --release --no-wasm-dry-run `
  --dart-define=API_BASE_URL=https://<YOUR-RENDER-SERVICE>.onrender.com/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<YOUR-WEB-CLIENT-ID>
```

> [!CAUTION]
> Do **NOT** create a `/* /index.html 200` `_redirects` file inside `optical_shop/web/` or `build/web/` when deploying to Cloudflare Workers Static Assets — Cloudflare rejects it with error `100324`.

### Step 6.2: Deploy with Wrangler
Run from the **repo root (`OpticalShop/`)**:

```powershell
Set-Location -Path ".."
npx wrangler login
npx wrangler deploy --assets=optical_shop/build/web --name=optimanager --compatibility-date=2026-12-01
```

### Step 6.3: Enable Public URL & Connect Back
1. Open **Cloudflare Dashboard → Workers & Pages → `optimanager` → Domains**.
2. Toggle **ON** the `workers.dev` URL (`https://optimanager.<your-subdomain>.workers.dev`).
3. Go back and paste that exact URL into:
   - **Render → Environment → `CORS_ORIGINS`** (save & redeploy).
   - **Google Cloud Console → OAuth Web Client → Authorized JavaScript origins**.

---

## Part 7: First-Time Shop Setup (Inside the App)

1. **Owner Sign-In:** Open your live URL and sign in with **Google**. (Public registration is disabled for security.)
2. **Shop Settings** (Sidebar → **Shop Settings**):
   - **1. SHOP BRANDING & LOGO CONFIGURATION:** Upload your shop logo. *(In production, logos are stored safely inside MongoDB as validated base64 `data:` URIs so they persist across Render restarts.)*
   - **2. STORE CONTACT & REGISTRATION DETAILS:** Shop name, phone, address, registration details.
   - **3. INVOICE & GST CONFIGURATION:** GST number, invoice prefix/settings.
   - **4. DATA BACKUP & EXPORT:** Periodic exports for peace of mind.
   - **5. AI ASSISTANT (GEMINI API):** Optional — paste this shop's own Gemini API key (stored encrypted) or leave blank to use the server's `GEMINI_API_KEY` fallback. Default model: `gemini-3.5-flash-lite` (low-token mode).
3. **Add Staff & Managers** (Sidebar → **Staff Roles**):
   - Click Add Staff / Manager → enter Name & Login Email → click **Send OTP**.
   - Ask the staff member for the **6-digit OTP** from their inbox (check Spam/Promotions too).
   - Click **Verify OTP** → set Phone, Role (**Manager** or **Staff**), and Login Password → **Create Account**.
4. **Role Access Summary:**
   - **Owner:** Full access (Google Login) — settings, finances, revenue reports, AI financial data, staff creation/deactivation.
   - **Manager:** Operations + team/settings as permitted (Email + Password).
   - **Staff:** Daily shop sections — Customers, POS Sales & Orders, Frames Inventory, Lens Spreadsheet, Invoices & PDF. Financial totals are automatically hidden from Staff AI chats.
5. **Quick Smoke Test After Setup:**
   - Create 1 test customer + OD/OS prescription.
   - Create 1 POS order → verify both PDF invoice templates (*With Lens Power* and *Without Lens Power*).
   - Ask **AI Assistant** a live query (e.g., *"Today's sales"*).
   - Sign out and test a Staff email/password login in an incognito tab.

---

## Part 8: Local Development Setup (Windows PowerShell)

### Terminal 1 — Backend
```powershell
Set-Location -Path "backend"
Copy-Item .env.example .env
# Edit backend/.env (MONGODB_URI, JWT_ACCESS_SECRET, SETUP_SECRET, GOOGLE_CLIENT_ID, etc.)
npm install
npm run dev
```

### Terminal 2 — Frontend
```powershell
Set-Location -Path "optical_shop"
flutter pub get
flutter run -d chrome `
  --dart-define=API_BASE_URL=http://localhost:5000/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<YOUR-WEB-CLIENT-ID>
```

*(In local `development` mode without Brevo/Resend/SMTP keys, OTP codes print directly in the backend console log as `[DEV ONLY] ... devOtp`.)*

### Verification Commands (Run Separately)
```powershell
# Backend tests
Set-Location -Path "backend"
npm test

# Flutter checks
Set-Location -Path "optical_shop"
flutter analyze
flutter test -j 2
```

---

## Part 9: Troubleshooting Quick Reference

| Error / Symptom | Root Cause | Exact Fix |
|---|---|---|
| `querySrv ENOTFOUND _mongodb._tcp...` | DNS SRV lookup failed in container | Use MongoDB Atlas's standard non-SRV `mongodb://` replica-set URI |
| `Error 400: origin_mismatch` | Frontend URL missing from Google OAuth | Add exact HTTPS URL to **Authorized JavaScript origins** in Google Cloud Console |
| `Invalid _redirects configuration [100324]` | `_redirects` file in Flutter web build | Delete `optical_shop/web/_redirects` & `build/web/_redirects`, redeploy |
| `There is nothing here yet` / `Error 1042` | `workers.dev` disabled or empty deploy | Run `npx wrangler deploy ...` and enable `workers.dev` toggle in **Domains** |
| `Email delivery ... not configured` | Typo in env var name (e.g. `BRAVO_API_KEY`) | Rename to exact **`BREVO_API_KEY`** & **`BREVO_FROM`** on Render and redeploy |
| `api key is not authorized for resource "transactional.email"` | Brevo key missing send scope | Generate a new `xkeysib-...` key with **Transactional emails** permission |
| `unrecognised IP address` | Brevo IP security blocking Render | Deactivate IP blocking at `app.brevo.com/security/authorised_ips` |
| `sender ... is not valid` | `BREVO_FROM` email not verified | Verify sender email at `app.brevo.com/senders/list` (green **Verified** badge) |
| `Connection timed out` on Send OTP | Slow DNS / wrong API URL / cold start | Confirm `API_BASE_URL` matches live Render URL & check Render **Logs** |
| `Logo upload failed (500)` | Old Docker image without DB logo storage | Pull latest `main` (production stores logo as base64 `data:` URI in MongoDB) |
| `gemini-2.5-flash is no longer available` | Deprecated model saved | Use `gemini-3.5-flash-lite` (auto-migrated by backend) |

---

## Part 10: Security & Client Handover Checklist

When setting up OptiManager for a **new optical shop client** (or after finishing your own setup):

- [ ] Give each shop its **own MongoDB database** (or dedicated Atlas cluster) and separate `JWT_ACCESS_SECRET` / `SETUP_SECRET`.
- [ ] **Rotate** any password or API key (MongoDB password, Brevo `xkeysib-` / `xsmtpsib-` keys, Resend keys, Gemini keys) that was ever pasted in chats or screenshots.
- [ ] Confirm `CORS_ORIGINS` contains **only** the live HTTPS domain (no `*`, no `localhost`).
- [ ] Confirm Google OAuth consent screen is **In production** and includes the client's frontend origin.
- [ ] Confirm Brevo sender Gmail shows green **Verified** badge (no custom domain required).
- [ ] Keep **GitHub repo private** and double-check `.env`, `backend/secrets/`, and `client_secret*.json` are never tracked (`git ls-files`).
- [ ] Optional: Save the client's own Gemini API key in **Shop Settings → 5. AI ASSISTANT (GEMINI API)** so they control their own free daily quota.
