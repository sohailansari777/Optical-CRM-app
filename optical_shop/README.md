# OptiManager — Flutter Frontend

Frontend client for **OptiManager** (Optical Shop Management Software), built with **Flutter**, **Riverpod**, and **Material 3**.

> For full-stack setup, environment variables, backend API details, and free production deployment (Render + Cloudflare Pages), see the root [`README.md`](../README.md).

---

## Key Features

- **Dashboard**: Real-time KPIs, `Revenue | Customers` chart toggle, compact axis formatting (`K`/`L`/`Cr`), tested at 10,000+ customer scale.
- **Role-Based Auth**: Owner signs in with **Google OAuth 2.0**; Staff & Managers sign in with **Email & Password** (`Forgot Password?` OTP supported, public register UI disabled).
- **Staff & Manager Access**: Owner/Manager can add team members via **DNS MX + 6-digit email OTP verification** (`Staff Roles` tab); Owner can toggle accounts Active/Disabled.
- **Customers & Prescriptions**: Directory, search, archive/restore, OD/OS prescription history (`SPH`, `CYL`, `AXIS`, `ADD`, `PD`).
- **POS Billing & Dual Invoices**: Real-time billing (`Asia/Kolkata`), partial/full payments, cancellations/refunds, WhatsApp bill sharing, and two PDF templates:
  - Detailed Invoice (with lens power)
  - Customer Invoice (without lens power)
- **Inventory & Dynamic Lens Spreadsheet**: Frame SKUs, low-stock alerts, stock logs, and customizable Excel-style lens boxes.
- **AI Assistant**: Low-token Gemini chat grounded in live shop data (`AI Assistant` tab), with Owner-only encrypted API key management inside **Shop Settings -> 5. AI ASSISTANT (GEMINI API)**.

---

## Quick Start

```powershell
flutter pub get

# Run locally in Chrome
flutter run -d chrome `
  --dart-define=API_BASE_URL=http://localhost:5000/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<YOUR-WEB-CLIENT-ID>
```

### Optional `--dart-define` Flags

| Flag | Description |
|---|---|
| `API_BASE_URL` | Backend REST base URL (default: `http://localhost:5000/api/v1` on web/desktop, `http://10.0.2.2:5000/api/v1` on Android emulator) |
| `AUTH_BASE_URL` | Optional separate auth server URL (defaults to `API_BASE_URL`) |
| `GOOGLE_CLIENT_ID` | Google OAuth 2.0 Web Client ID (also set in `web/index.html`) |
| `CLOUDFLARE_TURNSTILE_SITE_KEY` | Optional Cloudflare Turnstile public site key |

---

## Production Web Build (Cloudflare Workers Static Assets)

```powershell
flutter build web --release --no-wasm-dry-run `
  --dart-define=API_BASE_URL=https://<your-backend-domain>/api/v1 `
  --dart-define=GOOGLE_CLIENT_ID=<YOUR-WEB-CLIENT-ID>
```

From the repository root (`OpticalShop/`), deploy `optical_shop/build/web` with Wrangler:

```powershell
npx wrangler login
npx wrangler deploy --assets=optical_shop/build/web --name=optimanager --compatibility-date=2026-12-01
```

---

## Tests & Static Analysis

```powershell
flutter analyze
flutter test -j 2
```

---

## Documentation

- [Full Stack Setup & Deployment Guide](../README.md)
- [Architecture & Layout](docs/architecture.md)
- [Dynamic Lens Customization](docs/customization.md)
