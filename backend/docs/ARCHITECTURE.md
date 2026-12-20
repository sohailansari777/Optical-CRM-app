# OptiManager Backend Architecture & Design Document

## Architectural Pattern: Modular Layered Architecture

OptiManager is designed using a clean, layered architectural pattern that separates concerns across discrete boundaries:

```
Incoming Client Request (Flutter / Web)
                 │
                 ▼
        [ Security & Tracing ]
   (Helmet, CORS, Request-ID, Rate-Limiter)
                 │
                 ▼
          [ Routing Layer ]
       (Express Routes & Matcher)
                 │
                 ▼
        [ Middleware Layer ]
   (Zod Validation, JWT Auth, RBAC)
                 │
                 ▼
        [ Controller Layer ]
   (Unpack Request, Call Service, Format Response)
                 │
                 ▼
         [ Service Layer ]
   (Core Business Logic, Password Hashing, Token Issuance)
                 │
                 ▼
      [ Repository / Model Layer ]
   (Mongoose Schemas, Database Queries, Indexes)
                 │
                 ▼
     [ Dedicated MongoDB Instance ]
```

---

## The 6 Core Layers Explained

### 1. Security & Pre-Processing Layer
- **`helmet`**: Enforces strict HTTP security headers (CSP, HSTS, X-Content-Type-Options).
- **`cors`**: Validates request origin against configurable allowed origins or Flutter client domains.
- **`request-id`**: Injects `X-Request-Id` into request and response headers for distributed tracing.
- **`rate-limiter`**: Enforces strict request throttles on authentication and setup endpoints.

### 2. Routing Layer (`*.routes.js`)
- Declares endpoints (e.g., `POST /api/v1/auth/login`).
- Maps routes to controllers and attaches middlewares.
- **Rule**: Routes contain NO business logic and NO direct database queries.

### 3. Middleware Layer (`middlewares/`)
- **`authenticate.js`**: Decodes JWT access token, checks database to verify the account is active, and attaches `req.user` and `req.shopId`.
- **`authorize.js`**: Role-based access control (RBAC). Restricts endpoints to `'owner'`, `'manager'`, or `'staff'`.
- **`validate-request.js`**: Enforces Zod schemas against `req.body`, `req.query`, or `req.params`.
- **`error-handler.js`**: Normalizes all operational errors, database errors, and uncaught exceptions into standard JSON errors.

### 4. Controller Layer (`*.controller.js`)
- Receives validated request parameters.
- Invokes service functions.
- Formats standard HTTP responses via `sendSuccess(res, statusCode, data, message)`.
- Kept lean and decoupled from low-level storage details.

### 5. Service Layer (`*.service.js`)
- Orchestrates business logic:
  - Verifying password hashes with Argon2id.
  - Enforcing atomic bootstrapping for the initial owner.
  - Generating cryptographically secure random refresh tokens.
  - Detecting and revoking compromised session families upon token replay.

### 6. Repository & Model Layer (`*.model.js`, `*.repository.js`)
- Mongoose models defining schema constraints, default values, references, and indexes.
- Strips sensitive fields (such as `passwordHash` and `refreshTokenHash`) from API output.

---

## Detailed Request Lifecycle Example: `POST /api/v1/auth/login`

1. **Request Received**: The Flutter application sends an HTTP POST request to `/api/v1/auth/login` with `{ email, password }`.
2. **Security Headers**: `helmet()` attaches secure headers; `cors()` confirms caller eligibility.
3. **Trace ID**: `requestIdMiddleware` generates `req.id` (e.g., `42e47fa4-8ba0-4284-93e1-...`).
4. **Rate Limiting**: `authRateLimiter` increments client attempt counter. Rejects with 429 if limit exceeded.
5. **Validation**: `validateRequest(loginSchema)` verifies `email` is valid format and normalizes it to lowercase.
6. **Controller**: `authController.login` extracts email, password, User-Agent, and IP address, then calls `authService.login()`.
7. **Database Lookup**: `User.findOne({ email })` retrieves the user record with its `passwordHash`.
8. **Argon2id Verification**: `verifyPassword(user.passwordHash, password)` verifies the password in constant-time.
9. **Status Check**: Verifies `user.isActive === true`.
10. **Token Issuance**:
    - Creates a 15-minute signed JWT access token (`sub: user._id`, `shopId`, `role`).
    - Generates an 80-character cryptographically random refresh token.
    - Hashes the refresh token with SHA-256 and saves it in `sessions`.
11. **Response**: Controller calls `sendSuccess(res, 200, { accessToken, refreshToken, expiresIn, user, shop })`.
12. **Flutter Client**: Stores the tokens in Flutter Secure Storage and redirects to the Dashboard.
