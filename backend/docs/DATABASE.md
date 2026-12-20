# OptiManager Database Architecture & Schema Reference

## Overview & Multi-Tenancy Strategy

OptiManager implements an **isolated dedicated database architecture** per buyer/deployment.
Rather than mixing multiple independent optical businesses in a shared database with tenant discriminators (which risks data leaks and complex isolation logic), each commercial buyer receives:
1. Its own dedicated MongoDB database instance (or dedicated logical database on MongoDB Atlas).
2. Its own dedicated database credentials and connection string (`MONGODB_URI`).
3. Independent automated backups and point-in-time restore capabilities.
4. Complete regulatory and medical privacy isolation (HIPAA / GDPR compliance ready).

Even though each buyer has their own database, every operational entity contains a `shopId` field. This ensures future multi-branch extensions (e.g., Downtown Branch, Airport Branch) can be added seamlessly without refactoring.

---

## Connection Configuration

The application connects to MongoDB using Mongoose via `process.env.MONGODB_URI`.

### Supported Connection Schemes:
- **MongoDB Atlas (Cloud Cluster):**
  `mongodb+srv://<username>:<password>@cluster0.z9w17o.mongodb.net/<database_name>?retryWrites=true&w=majority`
- **Local MongoDB Server:**
  `mongodb://127.0.0.1:27017/opt_manager_dev`

### Connection Security & Reliability Rules:
- **Connection timeouts**: Configured with `serverSelectionTimeoutMS: 5000` and `connectTimeoutMS: 10000`.
- **Connection pooling**: `maxPoolSize: 20`, `minPoolSize: 2`.
- **Sensitive URI redaction**: Passwords and credentials in `MONGODB_URI` are automatically masked as `//*****:*****@` in server logs.
- **Pre-listen connection guarantee**: The Express server never binds to its HTTP port until the MongoDB connection is fully established and ready.

---

## Schema & Collection Reference

### 1. `shops`
Represents the optical business entity.

| Field | Type | Description | Constraints / Default |
|---|---|---|---|
| `_id` | ObjectId | Unique identifier | Primary key |
| `name` | String | Optical store or clinic name | Required, trimmed, 2–100 chars |
| `phone` | String | Primary contact phone number | Required, trimmed |
| `email` | String | Store contact email | Optional, lowercase, trimmed |
| `address` | String | Store physical address | Optional, max 250 chars |
| `currency` | String | ISO 4217 Currency Code (e.g. USD, EUR, INR) | Default: `'USD'`, length: 3 |
| `timezone` | String | Store timezone (e.g. 'America/New_York', 'UTC') | Default: `'UTC'` |
| `settings` | Object | Customizable operational settings | Subdocument: `taxPercentage`, `invoicePrefix`, `receiptFooterNote`, `enableWhatsAppAlerts` |
| `createdAt` | Date | Timestamp of registration | Managed by Mongoose |
| `updatedAt` | Date | Timestamp of last modification | Managed by Mongoose |

#### Indexes:
- `{ createdAt: -1 }`: Quick retrieval for administrative ordering.

---

### 2. `users`
Accounts for personnel operating the optical shop.

| Field | Type | Description | Constraints / Default |
|---|---|---|---|
| `_id` | ObjectId | Unique identifier | Primary key |
| `name` | String | Full name of the user | Required, trimmed, 2–100 chars |
| `email` | String | Normalized login email | Required, unique, lowercase, trimmed |
| `mobile` | String | Contact mobile number | Optional |
| `passwordHash` | String | Argon2id cryptographic hash | Required. **Never returned in API responses** (`toJSON` transform deletes this field) |
| `role` | String | Authorization role: `'owner'`, `'manager'`, `'staff'` | Enum, default: `'staff'` |
| `shopId` | ObjectId | Reference to `Shop` document | Required, Indexed |
| `isActive` | Boolean | Account status | Default: `true` |
| `createdAt` | Date | Creation timestamp | Managed by Mongoose |
| `updatedAt` | Date | Last update timestamp | Managed by Mongoose |

#### Indexes:
- `{ email: 1 }` (Unique): Enforces unique login identities.
- `{ shopId: 1, role: 1 }`: Accelerated team role queries.
- `{ shopId: 1, isActive: 1 }`: Accelerated active staff filtering.

---

### 3. `sessions`
Server-side refresh token tracking with replay-attack protection.

| Field | Type | Description | Constraints / Default |
|---|---|---|---|
| `_id` | ObjectId | Unique session ID | Primary key |
| `userId` | ObjectId | Reference to `User` | Required, Indexed |
| `shopId` | ObjectId | Reference to `Shop` | Required, Indexed |
| `refreshTokenHash` | String | SHA-256 hash of raw refresh token | Required, Indexed. **Plaintext tokens are never stored** |
| `userAgent` | String | Client User-Agent header | Tracking device metadata |
| `ipAddress` | String | Client IP address | Security audit logging |
| `expiresAt` | Date | Expiration timestamp | Required |
| `revokedAt` | Date | Revocation timestamp (null if active) | Default: `null` |
| `replacedBySessionId` | ObjectId | Pointer to next session in rotation family | Used for token reuse/replay detection |
| `createdAt` | Date | Session issuance time | Managed by Mongoose |
| `updatedAt` | Date | Last modification time | Managed by Mongoose |

#### Indexes:
- `{ expiresAt: 1 }` (`expireAfterSeconds: 0`): MongoDB TTL index for automatic background session document cleanup.
- `{ refreshTokenHash: 1, revokedAt: 1 }`: Fast session lookup during token refresh.

---

### 4. `installationstates`
Singleton synchronization document guaranteeing single-owner bootstrapping.

| Field | Type | Description | Constraints / Default |
|---|---|---|---|
| `_id` | ObjectId | Unique identifier | Primary key |
| `singletonKey` | String | Unique singleton key | Constant: `'OPTIC_INSTALLATION_SINGLETON'` (Unique index) |
| `isInitialized` | Boolean | Deployment bootstrapping status | Required, default: `false` |
| `initializedAt` | Date | Bootstrap completion timestamp | Default: `null` |
| `shopId` | ObjectId | Reference to primary `Shop` | Populated upon setup |
| `initialOwnerId` | ObjectId | Reference to primary `User` | Populated upon setup |

---

## Future Collections Roadmap (Planned Boundaries)

1. **`customers`**: Customer contact records, prescription history linkage, and purchase history.
2. **`prescriptions`**: Clinical optometric measurements: Right Eye (OD), Left Eye (OS), SPH, CYL, AXIS, ADD, PD, prism, and notes.
3. **`frames`**: Eyewear frames inventory, brands, models, barcode/SKU, wholesale cost, retail price, stock alerts.
4. **`lenses`**: Lens types (single vision, progressive, bifocal, blue cut, photochromic), custom grids.
5. **`orders_invoices`**: Financial transactions, payments, deposits, outstanding balances, items breakdown. All financial calculations must strictly use integer cents/smallest units to avoid floating-point errors.
