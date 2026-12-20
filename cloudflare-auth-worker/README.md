# OptiManager Cloudflare Auth Worker (100% Free Tier)

This Cloudflare Worker provides edge authentication for OptiManager with:
- **Cloudflare Turnstile** anti-bot protection (`https://challenges.cloudflare.com/turnstile/v0/siteverify`)
- **Direct Free Google OAuth 2.0** (no Firebase required)
- **Email & Password Login / Registration**
- **Forgot Password (6-digit OTP)**

## Two Operating Modes

### Mode A: Edge Gateway in front of your Node.js Backend (Recommended)
Keeps your existing MongoDB data (customers, prescriptions, orders, inventory) and free **Gmail SMTP** password reset emails working seamlessly:
1. Set `BACKEND_API_URL` in `wrangler.toml` (e.g., a free Cloudflare Tunnel pointing to `http://localhost:5000` or your hosted backend URL).
2. Set secrets:
   ```bash
   npx wrangler secret put TURNSTILE_SECRET_KEY
   npx wrangler secret put CLOUDFLARE_WORKER_SHARED_SECRET
   ```
3. Deploy:
   ```bash
   npx wrangler deploy
   ```

### Mode B: Standalone Cloudflare Workers + D1 SQLite
Runs completely on Cloudflare's free tier without a Node.js server:
1. Create a free D1 database:
   ```bash
   npx wrangler d1 create optimanager_auth_db
   ```
2. Uncomment `[[d1_databases]]` in `wrangler.toml` and paste your `database_id`.
3. Apply migrations:
   ```bash
   npm run d1:migrate:local   # or d1:migrate:remote
   ```
4. Set Worker secrets:
   ```bash
   npx wrangler secret put JWT_ACCESS_SECRET
   npx wrangler secret put TURNSTILE_SECRET_KEY
   ```
5. Run locally (`npm run dev` on `http://localhost:8787`) or deploy (`npm run deploy`).

## Free Gmail SMTP Setup (for Backend Forgot Password)
1. Enable 2-Step Verification on your Google Account.
2. Create a 16-character **App Password** at `https://myaccount.google.com/apppasswords`.
3. Add to `backend/.env`:
   ```env
   SMTP_HOST=smtp.gmail.com
   SMTP_PORT=465
   SMTP_USER=your-gmail@gmail.com
   SMTP_APP_PASSWORD=xxxx xxxx xxxx xxxx
   SMTP_FROM=OptiManager <your-gmail@gmail.com>
   ```
