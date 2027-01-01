# Phase 5B: Stability, Data Integrity, Supabase Migration Readiness & Security Report

**Base Commit**: `080b27e4d537c9cfea381a09622d282d4b755046` (`add customer product details screen`)
**Live `public.master_products` Status**: Read-only inspection only — **no tables modified, no migrations executed**.

---

## 1. Schema Comparison: Legacy `supabase_schema.sql` vs Live `public.master_products`

| Concept | Legacy `supabase_schema.sql` | Verified Live `public.master_products` | Status / Action |
|---|---|---|---|
| Primary Key | `id uuid` | `id uuid` | Compatible |
| Barcode | `barcode text` | `barcode_ean text` (nullable) | **Incompatible column name** |
| Brand | `brand text` | `brand_id uuid` (FK -> `public.brands.id`) | **Incompatible type & FK** |
| Category | `category text` | `category_id uuid` (FK -> `public.categories.id`) | **Incompatible type & FK** |
| Pack size | `pack_size text` | `weight_label text` (+ `net_weight_value`, `net_weight_unit`) | **Incompatible column name** |
| MRP | `mrp numeric(10,2)` | `default_mrp numeric` | **Incompatible column name** |
| Selling Ref Price | *(missing)* | `default_price numeric` | **Missing in legacy SQL** |
| Description | `contents_description text` | `description text` (+ `tagline`, `ingredients`, `nutrition jsonb`) | **Incompatible column name** |
| Active Flag | *(missing)* | `is_active boolean` | **Missing in legacy SQL** |
| Merchandising | *(missing)* | `slug`, `sku`, `is_veg`, `badge`, `is_featured`, `search_tags text[]`, `image_url` | **Missing in legacy SQL** |

### Additional Operational Schema Gaps Identified
1. **Local Demo IDs vs UUID FKs**: Seeded demo IDs (`p1`..`p12`, `shop-1`..`shop-3`, `ord-1042`, `addr-1`) are non-UUID strings. Inserting them directly into `shop_inventory.product_id uuid`, `order_items.product_id uuid`, or `orders.shop_id uuid` will fail foreign-key/UUID validation. Live Supabase rows and newly created local records already use RFC-4122 UUIDs (`generateUuidV4()`).
2. **Missing Tables in Legacy SQL**: `cart_items`, `saved_baskets`, `saved_basket_items`, `notifications`, and historical read-only `khata_entries`.
3. **Missing Columns in Legacy SQL**:
   - `shops`: `owner_name`, `walk_distance_label`, `delivery_radius_km`, `eta_minutes`, `storefront_photo`; `open_time`/`close_time` typed as `time` while Dart models and `shop_onboarding_requests` use `text` (`'7:00 AM'`).
   - `shop_inventory`: `is_low_stock`, `is_loose_weight`.
   - `orders`: `shop_name`, `shop_phone`, `customer_name`, `customer_phone`, `delivery_slot`, `voice_or_list_note`, `slip_photo_path`, `assigned_helper`, `cash_collected`.
   - `order_items`: `barcode`, `is_loose_weight`, `final_weight_kg`.
   - `order_issues`: `item_name` (legacy SQL had `order_item_id`, `customer_id`, `resolved`).
   - `profiles`: notification/sound preferences and `'admin'` role.
4. **Over-permissive Legacy RLS & Trigger Gaps**:
   - `"Owners manage own shop"` allowed owners to self-approve or edit post-approval GPS coordinates directly.
   - `"Participants update orders"` allowed skipping `missing_item_alert` approval or moving `cancelled` orders back to active states.
   - `"Participants manage order items"` granted `FOR ALL`, allowing price or line-item tampering after placement.
   - `recalculate_order_total()` lacked `SET search_path = public` and ignored loose-weight `final_weight_kg`.
   - `order_issues.reason` constraint used `'wrong_pack'` while Dart enum emits `'wrongPack'`.

All items above are resolved in **`flutter_app/supabase_schema_proposed.sql`** (reference schema only; not applied).

---

## 2. Migration Sequence (Local Operational Data -> Supabase)

1. **Freeze & Backup**
   - Export full local bundle via `repo.exportOperationalCsvBundle()` (now includes 16 CSV tables: `profiles`, `shop_onboarding_requests`, `shops`, `master_products`, `shop_inventory`, `customer_addresses`, `cart_items`, `orders`, `order_items`, `order_status_logs`, `order_issues`, `notifications`, `saved_baskets`, `saved_basket_items`, `khata_entries`, `metadata`).
   - Archive raw `SharedPreferences` JSON keys (`purchoony_operational_state_v1`, `_backup`, `_corrupted`).
2. **Provision Staging Project Schema**
   - Apply `supabase_schema_proposed.sql` to a **separate staging Supabase project** (or separate non-catalogue schema).
   - Never run `CREATE TABLE public.master_products` against the live catalogue database.
3. **Auth & ID Mapping Pass**
   - Create real Supabase Auth users for migrated profiles; build a deterministic `legacy_id -> auth.uid()` mapping table.
   - Map non-UUID legacy product IDs (`p1`..`p12`) to verified `public.master_products.id` UUIDs (by barcode EAN or manual curation) or exclude demo-only fixtures before production import.
   - Map non-UUID demo shop/order/address IDs via deterministic UUID mapping table so all FKs stay intact.
4. **Dry-Run Import (Dependency Order)**
   1. `profiles` -> 2. `addresses` -> 3. `shop_onboarding_requests` -> 4. `shops` -> 5. `shop_inventory` -> 6. `saved_baskets` & `saved_basket_items` -> 7. `cart_items` -> 8. `orders` (load historical `khata` orders with trigger disabled during backfill only) -> 9. `order_items` -> 10. `order_status_logs` -> 11. `order_issues` -> 12. `notifications` -> 13. `khata_entries`.
5. **Reconciliation Checks**
   - Verify row counts match source CSV exports.
   - Run `SELECT recalculate_order_total(id)` on sample orders and confirm parity with `PurchoonyOrder.adjustedTotal`.
   - Verify RLS with customer, shopkeeper, and admin test JWTs (cross-shop isolation, self-approval blocked, `cancelled` immutability).
6. **App Cutover**
   - Implement `SupabaseOperationalDataSource` behind the existing `OperationalDataSource` interface.
   - Supply `--dart-define=PURCHOONY_SUPABASE_URL` and `--dart-define=PURCHOONY_SUPABASE_PUBLISHABLE_KEY` via CI/build environment.
   - Keep local CSV export available during the canary window.

### Backup & Rollback Procedures
- **Pre-cutover Backup**: Take a PostgreSQL logical dump (`pg_dump --format=custom`) and Supabase Point-in-Time Recovery (PITR) snapshot immediately before import.
- **Trigger Rollback**: Disable `SupabaseConfig.isConfigured` (feature flag / build config rollback) to fall back cleanly to `LocalOperationalDataSource` without data loss.
- **Database Rollback**: Truncate newly added operational tables in reverse FK order or restore staging/prod snapshot from PITR. Never touch `public.master_products`, `categories`, or `brands`.

---

## 3. Security Review Findings & Pre-Production Requirements

### A. Demo Authentication Limitations (Critical before launch)
- Local/demo accounts store plaintext passwords in `SharedPreferences` (`LocalUserRecord.password`) and accept a hardcoded OTP (`fixedDemoOtp = '123456'`).
- **Required before launch**: Disable local demo auth completely when `SupabaseConfig.isConfigured == true`; rely exclusively on Supabase Auth (bcrypt/argon2 server-side password hashing, real email/SMS OTP with rate limits and expiration, never persist passwords locally or in CSV exports).

### B. Admin Authorization (Critical before launch)
- Current app gates `AdminApprovalScreen` via a client-side check (`email.toLowerCase() == 'admin@purchoony.in'`) and seeds that demo user in `PurchoonyRepository`.
- **Required before launch**: Remove client-side email gating and seeded admin credentials. Enforce `public.is_admin()` via `profiles.role = 'admin'` (or JWT custom claims) strictly in PostgreSQL RLS policies and `SECURITY DEFINER` RPCs (`admin_approve_shop_request`).

### C. Sensitive Local Data Storage (High)
- `SharedPreferences` stores unencrypted customer names, phone numbers, delivery addresses, order histories, and demo credentials on disk and exports `local_password` in `profiles.csv`.
- **Required before launch**: Exclude `local_password` from production CSV exports, migrate auth tokens to `flutter_secure_storage` (Android Keystore / iOS Keychain), and minimize cached PII on shared devices.

### D. Supabase API Key Handling (Medium)
- `SupabaseConfig` supports build-time overrides via `--dart-define`, which is good, but currently embeds a default project URL and `sb_publishable_*` key directly in source code.
- **Important**: Publishable/anon keys are safe for **read-only public catalogue access with strict RLS**, **never** ship a `service_role` or secret key in Flutter source or assets.
- **Required before launch**: Verify `public.master_products` RLS strictly allows `SELECT` only (`is_active = true`) for `anon`/`authenticated` and denies all `INSERT`/`UPDATE`/`DELETE`. Inject production URLs/keys exclusively via CI `--dart-define` flags.

### E. Pre-Production Security Checklist
- [ ] Real Supabase Auth enabled; local plaintext passwords & fixed OTP removed
- [ ] `admin@purchoony.in` demo account removed; server-side `is_admin()` RBAC verified
- [ ] RLS enabled & penetration-tested on every table (cross-tenant reads/writes blocked)
- [ ] `enforce_order_integrity` and `enforce_shop_approval_immutability` triggers active
- [ ] `service_role` key kept strictly server-side (Edge Functions / CI only)
- [ ] `master_products` table confirmed read-only for client roles
- [ ] Backups & PITR enabled on Supabase project
- [ ] Crash reporting & audit logging configured without logging PII or tokens
