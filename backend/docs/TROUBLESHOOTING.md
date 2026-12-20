# OptiManager Backend Troubleshooting Guide

Common issues, diagnostics, and step-by-step resolution steps.

---

## 1. MongoDB Connection Issues

### Symptom: `Server selection timed out after 5000 ms` or `MongooseServerSelectionError`
- **Cause 1**: The MongoDB Atlas IP Access List does not permit connections from your current server or machine.
  - **Resolution**: Open MongoDB Atlas -> **Network Access** -> Click **Add IP Address** -> Add your server IP or `0.0.0.0/0` (for development).
- **Cause 2**: Special characters in password not URL-encoded.
  - **Resolution**: If your password contains `@`, `#`, `:`, `%`, or `&`, URL-encode them (e.g. `@` becomes `%40`).
- **Cause 3**: Local MongoDB service is stopped.
  - **Resolution (Windows)**: Run PowerShell as Administrator: `Start-Service MongoDB`.
  - **Resolution (Linux)**: Run `sudo systemctl start mongod`.

---

## 2. Setup Route Fails (`INVALID_SETUP_SECRET`)
- **Cause**: The `setupSecret` field sent in the JSON body does not match `SETUP_SECRET` configured in `.env`.
- **Resolution**: Verify `.env` file on the server. Ensure there are no trailing whitespace characters or accidental line breaks.

---

## 3. Setup Route Returns `409 ALREADY_INITIALIZED`
- **Cause**: OptiManager has already been bootstrapped on this database.
- **Resolution**: By design, setup cannot be run twice. To log in, use `POST /api/v1/auth/login` with the credentials of the owner created during the first setup.

---

## 4. `TOKEN_REUSE_DETECTED` on Refresh
- **Cause**: A refresh token was presented that has already been rotated or revoked.
- **Resolution**: This is a security safeguard against replay attacks. The server automatically terminates all active sessions for that user. The user simply needs to log in again with their password to establish a clean new session.

---

## 5. Pre-flight Diagnostic Scripts
Always use the built-in diagnostic scripts before submitting bug reports:
```bash
# 1. Verify environment schema
npm run check-env

# 2. Test active DB connection
node scripts/test-db-connection.js

# 3. Run complete integration test suite
npm test
```
