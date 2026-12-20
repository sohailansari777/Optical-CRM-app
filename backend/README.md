# OptiManager Backend

> Commercial Optical Shop Management Application Backend (Node.js, Express, MongoDB, Argon2id, JWT, Zod).

OptiManager is an enterprise backend built for independent commercial deployment per buyer. Each optical business operates with its own configuration, dedicated database, and secure owner account.

---

## Architecture Highlights
- **Single-Tenant per Deployment**: No shared multitenant data pollution; each buyer has their own isolated MongoDB database.
- **Layered Clean Architecture**: Strict separation of concerns (Route → Middleware → Controller → Service → Model → MongoDB).
- **Argon2id Hashing**: Password hashing with memory-hardened parameters resistant to GPU attacks.
- **Dual-Token Authentication**: Short-lived JWT access tokens (15m) + SHA-256 hashed server-side refresh sessions with token rotation and replay detection.
- **Bootstrap Initialization**: Initial setup is protected by a high-entropy secret and atomic database lock. Public sign-up is disabled.
- **Zero Sensitive Data Exposure**: Passwords, tokens, and database credentials are automatically redacted from logs, JSON serialization, and error handlers.

---

## Technology Stack
- **Runtime**: Node.js v20+ with ES Modules (`import/export`)
- **Web Framework**: Express.js
- **Database & ODM**: MongoDB with Mongoose
- **Validation**: Zod
- **Password Security**: Argon2id (`argon2`)
- **Authentication**: `jsonwebtoken` & `crypto`
- **Security Middlewares**: Helmet, CORS, `express-rate-limit`
- **Structured Logging**: Pino with sensitive field redaction
- **Automated Testing**: Vitest + Supertest

---

## Directory Structure
```
backend/
├── src/
│   ├── app.js                      # Express application factory & middleware setup
│   ├── server.js                   # Server bootstrap & graceful shutdown handler
│   ├── config/
│   │   ├── env.js                  # Startup environment validation with Zod
│   │   ├── database.js             # Mongoose connection with lifecycle hooks
│   │   ├── cors.js                 # Configurable CORS policy
│   │   └── logger.js               # Structured Pino logger with redactions
│   ├── modules/
│   │   ├── setup/                  # Initial owner bootstrap workflow
│   │   ├── auth/                   # Login, refresh rotation, logout, me
│   │   ├── users/                  # Staff & team user management
│   │   ├── shops/                  # Shop details & operational settings
│   │   └── sessions/               # Server-tracked refresh sessions
│   ├── middlewares/
│   │   ├── authenticate.js         # JWT verification & active user verification
│   │   ├── authorize.js            # Role-based authorization (owner/manager/staff)
│   │   ├── validate-request.js     # Zod payload validation
│   │   ├── request-id.js           # Distributed tracing request ID
│   │   ├── error-handler.js        # Centralized operational error normalization
│   │   └── not-found.js            # 404 handler
│   └── utils/
│       ├── app-error.js            # Standard operational AppError class
│       ├── async-handler.js        # Express async wrapper
│       ├── password.js             # Argon2id hashing & verification
│       ├── token.js                # JWT signing & SHA-256 token hashing
│       └── response.js             # Uniform JSON response helpers
├── tests/
│   ├── setup.js                    # Isolated MongoDB test harness
│   └── integration/
│       ├── health.test.js          # Liveness & readiness tests
│       ├── setup.test.js           # First-owner setup integration tests
│       ├── auth.test.js            # Login, refresh rotation, replay detection tests
│       └── users.test.js           # User management & RBAC tests
├── scripts/
│   ├── check-env.js                # Pre-flight environment check
│   ├── test-db-connection.js       # Safe database connectivity diagnostic
│   └── create-indexes.js           # Schema index builder
├── docs/
│   ├── ARCHITECTURE.md
│   ├── AUTHENTICATION.md
│   ├── DATABASE.md
│   ├── API_REFERENCE.md
│   ├── INSTALLATION.md
│   ├── BACKUP_RESTORE.md
│   ├── TROUBLESHOOTING.md
│   └── FLUTTER_INTEGRATION.md
├── Dockerfile
├── docker-compose.yml
├── .env.example
├── .gitignore
└── package.json
```

---

## Getting Started

### 1. Configure `.env`
Copy the environment template:
```bash
cp .env.example .env
```
Fill in your configuration:
- For Local MongoDB: `MONGODB_URI=mongodb://127.0.0.1:27017/opt_manager_dev`
- For Atlas: `MONGODB_URI=mongodb+srv://<USER>:<PASS>@cluster0.z9w17o.mongodb.net/opt_manager_dev?retryWrites=true&w=majority`

### 2. Verify Pre-flight Requirements
```bash
npm run check-env
node scripts/test-db-connection.js
```

### 3. Run Automated Tests
```bash
npm test
```

### 4. Start the Development Server
```bash
npm run dev
```

### 5. Check System Readiness
```bash
curl http://localhost:5000/api/v1/ready
```
Returns:
```json
{
  "success": true,
  "data": {
    "status": "READY",
    "checks": {
      "database": "UP",
      "application": "UP"
    }
  }
}
```
