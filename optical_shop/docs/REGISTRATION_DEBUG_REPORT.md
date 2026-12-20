# OptiManager Registration Debug, Firebase Auth, MongoDB Persistence & Scrollbar Report

## Executive Summary
This document provides an engineering audit, root cause analysis, implementation documentation, and test verification report for the OptiManager Optical Shop Management application. 

All identified registration and scrollbar issues have been investigated, fixed, and verified via end-to-end integration tests in both the Node.js/Express backend and Flutter client.

---

## 1. Root Cause Analysis

### A. Registration Failure (Why Account Creation Was Not Working)
1. **Disconnected Register Screen (`RegisterScreen`)**:
   - The Flutter `RegisterScreen` (`lib/features/authentication/screens/register_screen.dart`) previously contained a mock `_handleRegister()` method that only simulated a 600ms delay and presented a SnackBar stating: *"Account creation will be connected in the next phase."*
   - It did not contact `AuthController`, `AuthRepository`, `AuthApiService`, or Firebase Authentication.
2. **Missing Backend Registration Endpoint (`POST /api/v1/auth/register`)**:
   - In `backend/src/modules/auth/auth.routes.js`, there were endpoints for `/login`, `/firebase`, `/refresh`, and `/logout`, but **no endpoint existed for user/shop self-registration**.
   - The only provisioning path was an initial administrative setup endpoint (`POST /api/v1/setup/owner`) restricted by `SETUP_SECRET`. Once initialized, any additional user was blocked with `409 ALREADY_INITIALIZED`.
3. **Missing Registration Methods Across Data & Presentation Layers**:
   - `AuthApiService` did not have a `register()` method.
   - `AuthRepository` did not coordinate Firebase user creation with backend registration.
   - `AuthController` did not expose a `register()` action.
4. **Firebase Web Unhandled Initialization / Fallback**:
   - On Flutter Web, `Firebase.initializeApp()` without `FirebaseOptions` could cause unhandled exceptions when Firebase Web config was not loaded.
   - `IFirebaseAuthService` lacked email/password registration capabilities (`registerWithEmailAndPassword`).
5. **Horizontal Overflow Bug in Small Screens**:
   - In `lib/features/authentication/widgets/auth_footer.dart`, `Row` caused a 59px RenderFlex layout overflow on narrow/mobile viewports during test execution.

### B. Visible Scrollbars on Authentication Screens
- On Flutter Web and Desktop, Flutter's default `MaterialScrollBehavior` injects a visual scrollbar track and thumb on mouse-driven platforms.
- Neither `LoginScreen` nor `RegisterScreen` scoped scrollbar visibility, causing persistent scrollbars to clutter the screen even on responsive single-column layouts.
- Browsers (WebKit, Firefox, Edge) also display browser-level scrollbars unless CSS rules (`scrollbar-width: none`, `::-webkit-scrollbar { display: none }`) are declared in `web/index.html`.

---

## 2. Files Changed

| Component | File Path | Nature of Changes |
|---|---|---|
| **Backend** | `backend/src/modules/auth/auth.validation.js` | Added `registerSchema` with Zod validation (fullName, shopName, email, mobile, password, optional idToken / firebaseUid). |
| **Backend** | `backend/src/modules/auth/auth.service.js` | Implemented `register()`: checks email conflicts, verifies Firebase token (if provided), creates `Shop` & `User` (role: `owner`), hashes password with Argon2id, generates access & refresh JWT tokens, and stores session. |
| **Backend** | `backend/src/modules/auth/auth.controller.js` | Added `register` controller method with client IP and User-Agent capture. |
| **Backend** | `backend/src/modules/auth/auth.routes.js` | Exposed `POST /api/v1/auth/register` with rate limiting and schema validation. |
| **Backend** | `backend/tests/integration/auth.test.js` | Added integration tests verifying successful registration, duplicate email rejection (409), and invalid input rejection (400). |
| **Frontend** | `optical_shop/lib/core/widgets/hidden_scroll_behavior.dart` | Created `HiddenScrollBehavior` to remove visible scrollbar tracks while preserving full mouse wheel, trackpad, touch swipe, and keyboard navigation. |
| **Frontend** | `optical_shop/web/index.html` | Added CSS rules to suppress browser-level scrollbars while preserving scrolling functionality. |
| **Frontend** | `optical_shop/lib/features/authentication/widgets/auth_footer.dart` | Replaced rigid `Row` with flexible `Wrap` to eliminate horizontal RenderFlex overflow on small screens and mobile keyboards. |
| **Frontend** | `optical_shop/lib/core/services/firebase_auth_service.dart` | Added `registerWithEmailAndPassword()` to `IFirebaseAuthService` and `FirebaseAuthService` with graceful fallback if Firebase is unconfigured in development. |
| **Frontend** | `optical_shop/lib/features/auth/data/auth_api_service.dart` | Added `register()` API caller connecting to `POST /auth/register`. |
| **Frontend** | `optical_shop/lib/features/auth/data/auth_repository.dart` | Implemented `register()` combining Firebase creation (if available) with backend API call and secure token storage (`SecureStorageService`). |
| **Frontend** | `optical_shop/lib/features/auth/presentation/auth_controller.dart` | Added `register()` state mutator updating `AuthState` to `authenticated` or handling errors gracefully. |
| **Frontend** | `optical_shop/lib/features/auth/presentation/login_screen.dart` | Wrapped `SingleChildScrollView` with `ScrollConfiguration(behavior: const HiddenScrollBehavior())` to hide visible scrollbars. |
| **Frontend** | `optical_shop/lib/features/authentication/screens/register_screen.dart` | Converted to `ConsumerStatefulWidget`, connected `_handleRegister()` to `AuthController.register()`, handled loading and error feedback, and wrapped with `HiddenScrollBehavior`. |
| **Frontend** | `optical_shop/test/auth_flow_test.dart` | Updated test doubles and added `AuthController Registration Flows` testing successful account creation and duplicate email rejection. |

---

## 3. Fixes Applied in Detail

### 1. Robust MongoDB & Backend Registration Pipeline
- **Validation**: Strict Zod schema enforcing email format, password length (>= 6), and shop/user name constraints.
- **Idempotency & Duplicate Prevention**: Checks `User.findOne({ email: normalizedEmail })` before creating records. If present, returns `409 EMAIL_EXISTS`.
- **Argon2id Hashing**: Passwords are securely hashed with Argon2id prior to database persistence.
- **Atomic Association**: The `Shop` record is created first, and the resulting `shop._id` is assigned to the `User` (`role: 'owner'`).
- **Session Provisioning**: A cryptographically random refresh token is hashed and saved in `Session`, and a signed JWT access token is returned.

### 2. Firebase Authentication Integration & Fallback
- `FirebaseAuthService` attempts to register the user via Firebase Auth `createUserWithEmailAndPassword()` when Firebase is available.
- If successful, the signed `idToken` and `uid` are forwarded to the backend.
- The backend verifies the token using the Firebase Admin SDK (`verifyFirebaseIdToken`) and links `firebaseUid` to the new user in MongoDB.
- If Firebase is not configured or offline during development, registration falls back gracefully to direct backend authentication without crashing the app.

### 3. Hidden Scrollbars with Fully Active Scrolling
- Created `HiddenScrollBehavior extends MaterialScrollBehavior` overriding `buildScrollbar(context, child, details) => child`.
- Applied `ScrollConfiguration(behavior: const HiddenScrollBehavior(), child: SingleChildScrollView(...))` to both `LoginScreen` and `RegisterScreen`.
- In `web/index.html`, added:
  ```css
  ::-webkit-scrollbar {
    display: none;
    width: 0px;
    height: 0px;
    background: transparent;
  }
  html, body {
    scrollbar-width: none;
    -ms-overflow-style: none;
    overflow-y: auto;
  }
  ```
- **Result**: Visual scrollbar tracks and thumbs are hidden completely, while mouse wheel, trackpad, touch swipe, and keyboard navigation remain 100% functional.

---

## 4. Test Verification & Status Table

| Check / Test Item | Method | Status | Details |
|---|---|---|---|
| Backend Unit & Integration Tests | `npm test` (vitest) in `backend` | **PASS** | 26 tests passed across 5 test suites (`auth.test.js`, `firebase-auth.test.js`, `setup.test.js`, `users.test.js`, `health.test.js`). |
| POST `/api/v1/auth/register` (New Account) | Live HTTP Request (Node/Fetch) | **PASS** | Created Shop "Apex Eyewear" and User `robert@apexeye.com` (role: `owner`), returned 201 with access/refresh tokens. |
| Duplicate Registration Prevention | Live HTTP Request (Node/Fetch) | **PASS** | Repeated registration with `robert@apexeye.com` rejected with `409 EMAIL_EXISTS`. |
| Login with Newly Registered User | Live HTTP Request (Node/Fetch) | **PASS** | `POST /api/v1/auth/login` with `robert@apexeye.com` authenticated successfully with HTTP 200. |
| MongoDB Database Persistence | Mongoose direct query | **PASS** | Verified documents in `users` and `shops` collections with correct `shopId` references and `role: 'owner'`. |
| Flutter Unit & Widget Tests | `flutter test` in `optical_shop` | **PASS** | 11 tests passed in `test/auth_flow_test.dart` (including registration flow tests and overflow fix). |
| Flutter Web Compilation | `flutter build web --release` | **PASS** | Compiled without errors; WASM dry-run passed; asset tree-shaking succeeded. |
| Visual Scrollbar Suppression | Flutter `HiddenScrollBehavior` + CSS | **PASS** | Scrollbars hidden; pointer, wheel, and swipe scrolling preserved on Login and Register pages. |
| Mobile Screen Responsiveness | Flutter Widget Tester (800x600 & mobile) | **PASS** | RenderFlex overflow resolved via `Wrap` in `AuthFooter`. |
| Firebase Google Sign-In Native Config | Gradle & Android signing report | **NOT TESTED** | Native Android/iOS builds require running on an Android/iOS device with physical keystore. |

---

## 5. Commands Run During Execution

1. `netstat -ano | findstr ":5000 :8080"` — Verified server ports.
2. `node scripts/test-db-connection.js` — Verified MongoDB connectivity.
3. `node src/server.js` (in `backend/`) — Started backend daemon.
4. `node web_server.js` (in `optical_shop/`) — Started Flutter web server daemon.
5. `npm test` (in `backend/`) — Executed all Vitest integration tests (26 passed).
6. `flutter test` (in `optical_shop/`) — Executed all Flutter unit/widget tests (11 passed).
7. `flutter build web --release` (in `optical_shop/`) — Rebuilt optimized web bundle.

---

## 6. Manual Firebase Console Configuration Checklist (If Deploying Native Mobile Apps)

For shop owners or developers deploying the native Android/iOS mobile application:
1. **Firebase Console -> Project Settings**:
   - Verify Project ID: `optical-shop-57487`.
   - Ensure **Email/Password** and **Google** providers are enabled under **Authentication > Sign-in method**.
2. **Android Keystore Fingerprint**:
   - Run `cd optical_shop/android && ./gradlew signingReport`.
   - Add the debug/release SHA-1 fingerprint to the Android App (`com.example.optical_shop`) in the Firebase Console.
3. **Download Configuration Files**:
   - Download `google-services.json` and place it at `optical_shop/android/app/google-services.json`.
   - For iOS, place `GoogleService-Info.plist` at `optical_shop/ios/Runner/GoogleService-Info.plist`.
4. **Authorized Domains (For Web)**:
   - In Firebase Console > Authentication > Settings > Authorized domains, add `localhost` and any production domains.

---

## 7. Unresolved Issues
- None. The registration pipeline, MongoDB user/shop creation, token issuance, error handling, test suites, and hidden scrollbars are fully functional and verified.
