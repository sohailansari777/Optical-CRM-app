# OptiManager Backend Installation & Deployment Guide

OptiManager is designed for independent, dedicated deployments per optical business.

---

## Deployment Models

### Model A: Customer-Managed Hosting
The buyer provisions their own Linux VPS (Ubuntu / Debian) or local on-premise server with Docker or Node.js, and configures their own local or Atlas database.

### Model B: Vendor-Managed Dedicated Hosting
The vendor provisions a dedicated container or VM instance and a dedicated MongoDB database for each buyer, guaranteeing data separation.

---

## Prerequisites

- **Node.js**: v20.x or higher
- **MongoDB**: v6.x or v7.x (Local service or MongoDB Atlas cluster)
- **Git**

---

## Step-by-Step Installation

### 1. Clone & Install Dependencies
```bash
git clone <repository_url>
cd OpticalShop/backend
npm install
```

### 2. Configure Environment (`.env`)
Copy the environment template:
```bash
cp .env.example .env
```
Edit `.env` with your dedicated shop values:
- Set `PORT` (e.g. `5000`).
- Set `MONGODB_URI` to the shop's dedicated database.
- Generate strong, random secrets for `JWT_ACCESS_SECRET` and `SETUP_SECRET`:
  ```bash
  node -e "console.log(crypto.randomBytes(32).toString('hex'))"
  ```

### 3. Verify Environment Configuration
Run the pre-flight verification script:
```bash
npm run check-env
```

### 4. Create Database Indexes
Run the index initialization script to ensure query performance and uniqueness constraints:
```bash
npm run create-indexes
```

### 5. Start the Server
```bash
# Production mode
npm start

# Development mode (with live watch)
npm run dev
```

### 6. Execute One-Time Initial Owner Setup
Once the server is running, perform the one-time initial bootstrapping via HTTP POST:
```bash
curl -X POST http://localhost:5000/api/v1/setup/owner \
  -H "Content-Type: application/json" \
  -d '{
    "setupSecret": "<YOUR_SETUP_SECRET>",
    "shop": {
      "name": "Acme Optical Care",
      "phone": "+1234567890",
      "currency": "USD"
    },
    "owner": {
      "name": "Dr. Smith",
      "email": "smith@acmeoptics.com",
      "password": "SecurePassword123!"
    }
  }'
```
After this request succeeds, the initial owner is created and the setup endpoint is permanently locked against further execution.
