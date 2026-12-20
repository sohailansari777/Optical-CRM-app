# OptiManager REST API Reference

Base URL: `http://localhost:5000/api/v1`

All responses follow the standard JSON envelope format:
```json
// Success
{
  "success": true,
  "data": { ... }
}

// Error
{
  "success": false,
  "error": {
    "code": "ERROR_CODE",
    "message": "Human readable message",
    "details": []
  }
}
```

---

## 1. System & Health

### `GET /health`
- **Purpose**: Verify application process liveness.
- **Auth**: None.
- **Response `200`**:
  ```json
  {
    "success": true,
    "data": {
      "status": "UP",
      "uptime": 120,
      "timestamp": "2026-10-09T06:20:00.000Z",
      "service": "OptiManager Backend"
    }
  }
  ```

### `GET /ready`
- **Purpose**: Verify end-to-end readiness including MongoDB connectivity.
- **Auth**: None.
- **Response `200` (Ready)**:
  ```json
  {
    "success": true,
    "data": {
      "status": "READY",
      "checks": {
        "database": "UP",
        "application": "UP"
      },
      "timestamp": "2026-10-09T06:20:00.000Z"
    }
  }
  ```
- **Response `503` (Not Ready)**:
  ```json
  {
    "success": false,
    "error": {
      "code": "SERVICE_UNAVAILABLE",
      "message": "Database connection is not ready."
    }
  }
  ```

---

## 2. Initial Setup

### `GET /setup/status`
- **Purpose**: Check if this optical shop deployment is already bootstrapped.
- **Auth**: None.
- **Response `200`**:
  ```json
  {
    "success": true,
    "data": {
      "isInitialized": false,
      "initializedAt": null
    }
  }
  ```

### `POST /setup/owner`
- **Purpose**: Initialize shop profile and primary owner account. Can only be invoked once.
- **Auth**: Protected by `setupSecret` (matching `SETUP_SECRET` from `.env`).
- **Body**:
  ```json
  {
    "setupSecret": "your_secure_setup_secret_here",
    "shop": {
      "name": "Vision Care Center",
      "phone": "+15551234567",
      "email": "contact@visioncare.com",
      "currency": "USD",
      "timezone": "America/New_York"
    },
    "owner": {
      "name": "Dr. Sarah Connor",
      "email": "owner@visioncare.com",
      "password": "Password123!",
      "mobile": "+15559876543"
    }
  }
  ```
- **Response `201`**:
  ```json
  {
    "success": true,
    "data": {
      "shop": { "id": "...", "name": "Vision Care Center", "currency": "USD" },
      "owner": { "id": "...", "name": "Dr. Sarah Connor", "email": "owner@visioncare.com", "role": "owner" }
    }
  }
  ```

---

## 3. Authentication & Sessions

### `POST /auth/login`
- **Purpose**: Authenticate user and receive access & refresh tokens.
- **Auth**: None (Rate limited: 20 req/15min).
- **Body**:
  ```json
  {
    "email": "owner@visioncare.com",
    "password": "Password123!"
  }
  ```
- **Response `200`**:
  ```json
  {
    "success": true,
    "data": {
      "accessToken": "eyJhbGciOi...",
      "refreshToken": "4a71d...",
      "expiresIn": 900,
      "user": {
        "id": "...",
        "name": "Dr. Sarah Connor",
        "email": "owner@visioncare.com",
        "role": "owner"
      },
      "shop": {
        "id": "...",
        "name": "Vision Care Center",
        "currency": "USD"
      }
    }
  }
  ```

### `POST /auth/refresh`
- **Purpose**: Exchange refresh token for new access and rotated refresh token.
- **Body**:
  ```json
  {
    "refreshToken": "4a71d..."
  }
  ```
- **Response `200`**:
  ```json
  {
    "success": true,
    "data": {
      "accessToken": "eyJhbGciOi...",
      "refreshToken": "new_rotated_token_...",
      "expiresIn": 900
    }
  }
  ```

### `POST /auth/logout`
- **Purpose**: Revoke current session.
- **Body**: `{ "refreshToken": "..." }`

### `POST /auth/logout-all`
- **Purpose**: Terminate all active sessions on all devices for authenticated user.
- **Auth**: Bearer Token.

### `GET /auth/me`
- **Purpose**: Retrieve current logged-in user and shop profile.
- **Auth**: Bearer Token.

---

## 4. User Management

### `GET /users`
- **Auth**: Bearer Token (`owner` or `manager`).
- **Response `200`**: List of users in current shop.

### `POST /users`
- **Auth**: Bearer Token (`owner` or `manager`).
- **Body**:
  ```json
  {
    "name": "Alex Staff",
    "email": "alex@visioncare.com",
    "password": "Password123!",
    "role": "staff",
    "mobile": "+15550001111"
  }
  ```

### `PATCH /users/:id/status`
- **Auth**: Bearer Token (`owner` only).
- **Body**: `{ "isActive": false }`
- **Response `200`**: Updated user status.

---

## 5. Shop Management

### `GET /shops/current`
- **Auth**: Bearer Token.
- **Response `200`**: Complete profile and settings for the authenticated user's shop.

### `PATCH /shops/current`
- **Auth**: Bearer Token (`owner` only).
- **Body**: Updated store name, phone, address, tax rate, or invoice prefix.
