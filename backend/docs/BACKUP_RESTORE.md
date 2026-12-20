# OptiManager Database Backup & Disaster Recovery Guide

Because OptiManager provisions dedicated databases per buyer, each buyer's data can be backed up and restored completely independently without taking down other tenants.

---

## 1. Automated Backups with `mongodump`

### A. Backing Up a Local MongoDB Database
```bash
# Dump dedicated database into a timestamped directory
mongodump --uri="mongodb://127.0.0.1:27017/opt_manager_shop1" --out="./backups/$(date +%Y-%m-%d_%H%M%S)"
```

### B. Backing Up MongoDB Atlas Database
```bash
mongodump --uri="mongodb+srv://<USER>:<PASS>@cluster0.z9w17o.mongodb.net/opt_manager_shop1" --gzip --archive="./backups/shop1_$(date +%Y%m%d).archive"
```

---

## 2. Restoring a Database with `mongorestore`

### A. Restoring to Local Database
```bash
mongorestore --uri="mongodb://127.0.0.1:27017/opt_manager_shop1" --drop ./backups/2026-10-09_120000/opt_manager_shop1
```
*(Note: `--drop` clears existing collections in target database before restoring).*

### B. Restoring to Atlas Cloud
```bash
mongorestore --uri="mongodb+srv://<USER>:<PASS>@cluster0.z9w17o.mongodb.net/opt_manager_shop1" --gzip --archive="./backups/shop1_20261009.archive" --drop
```

---

## 3. Recommended Automated Backup Policy
- **Daily Snapshots**: Automated cron script running `mongodump` at 02:00 AM local time.
- **Retention**: Keep 7 daily backups, 4 weekly backups, and 12 monthly archives in an encrypted S3 bucket or off-site storage.
- **Atlas Automated Backups**: If using MongoDB Atlas M10+ tier, enable Continuous Cloud Backups with point-in-time recovery.
