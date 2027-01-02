# Purchoony / MuhallaMart — Project Handoff for AI Studio Prompting

Use this brief as the current project context when asking ChatGPT to create or refine prompts for Google AI Studio. Keep prompts incremental: ask AI Studio to change only the requested feature, preserve existing behavior, and return implementation-ready changes that fit this Flutter repository.

## ChatGPT instructions for future AI Studio prompts

When helping with the next feature:

1. First understand the current status and architecture in this brief. If the user supplies newer code, patches, errors, or decisions, treat those as more current and update this brief when appropriate.
2. Ask for clarification only when a product or security decision cannot safely be inferred. Otherwise make a reasonable, explicit assumption.
3. Produce a precise, copy-ready prompt for AI Studio—not a generic feature idea. Include the relevant user flow, screens, models, repository/data-source boundaries, validation, error/loading/empty states, and acceptance criteria.
4. Tell AI Studio to inspect the existing project before editing, reuse current patterns and dependencies, avoid unrelated rewrites, and preserve local-demo behavior unless the request explicitly changes it.
5. Ask for focused tests and a concise summary of files changed and commands to validate. Do not ask AI Studio to expose secrets, bypass authentication, or apply database migrations automatically.
6. Distinguish confirmed implementation from planned work and user-reported Supabase state. Never claim an unverified feature or migration succeeded.

## Product

Purchoony is a Flutter mobile-first neighborhood kirana ordering app, also targeting iOS and web. Customers discover nearby shops, browse products, manage carts, place Cash on Delivery (COD) orders, track fulfillment, and report issues. Shopkeepers register a shop, maintain stock, review/pack orders, and deliver locally. An admin flow handles shop approval.

Current product capabilities include:

- Customer and shopkeeper modes, role switching, profiles and saved addresses.
- Nearby shops and shop location selection using OpenStreetMap, foreground GPS, and manual location selection.
- Product catalogue and product details; shop inventory controls stock availability and shop-specific prices.
- Separate carts per shop, COD checkout, order tracking, receipts, order history, missing-item handling, ratings, issue reporting, and reorder flows.
- Shop registration/onboarding and admin shop approval.
- Barcode scanning for shop inventory/packing workflows.
- Persistent local operational state for demo/testing.

## Repository and run commands

- Flutter project: `flutter_app/`
- Primary state/business logic: `flutter_app/lib/services/purchoony_repository.dart`
- App entry/routing: `flutter_app/lib/main.dart`
- Models: `flutter_app/lib/models/models.dart`
- Backend configuration: `flutter_app/lib/config/supabase_config.dart`
- Android device used for testing: `00366766J000268` (A009P)

Local demo mode (current default; OTP is `123456`):

```powershell
Set-Location C:\muhalla\repo\muhallamart\flutter_app; flutter run -d 00366766J000268
```

Real Supabase Email OTP mode is opt-in:

```powershell
Set-Location C:\muhalla\repo\muhallamart\flutter_app; flutter run -d 00366766J000268 --dart-define=PURCHOONY_ENABLE_SUPABASE_AUTH=true
```

In Supabase mode, signup uses a password and requires the real six-digit OTP sent by Supabase; subsequent sign-in uses the same email and password. `123456` is only the local demo OTP. Real Supabase SMTP and signup OTP have been tested successfully.

## Architecture and data boundaries

- `PurchoonyRepository` is the shared app state and business-logic layer.
- Authentication is abstracted behind `AuthDataSource`, with local-demo and Supabase-auth implementations. Supabase Auth is selected only when explicitly enabled and configured.
- `OperationalDataSource` currently persists shops, inventory, carts, orders, and related operational state locally through SharedPreferences. The operational data migration to Supabase has not been completed.
- The catalogue can read active products from the existing `public.master_products` table through a read-only data source. Do not assume the operational tables are live in Supabase.
- The catalogue's live schema differs from the legacy schema; use existing catalogue adapters/models and the Phase 5B migration/security report as context before proposing schema changes.
- Keep client-side roles untrusted. In Supabase mode, the backend profile is authoritative; never grant admin based on an email, user metadata, local storage, or client-supplied role.

## Current authentication and Supabase status

- Real Supabase Email/Password authentication is working. Signup creates the account and sends a Supabase-generated OTP; the user enters it to verify. Subsequent sign-in uses the same email and password. Confirm email is enabled, the Confirm signup template uses `{{ .Token }}`, the OTP length is six digits, and custom Gmail SMTP has sent successfully.
- Supabase Auth is opt-in with `--dart-define=PURCHOONY_ENABLE_SUPABASE_AUTH=true`. Local demo mode remains the default and uses OTP `123456`.
- Phase 6A SQL was run by the user. They verified `public.profiles`, `public.user_roles`, and `public.legacy_identity_map` exist with RLS enabled and forced. A verified admin account was provisioned server-side. Do not rerun the schema or repeat admin provisioning.
- Auth identity and credentials are managed by Supabase Auth (`auth.users`); app profile and role are in `public.profiles`; `user_roles` records admin grants. The app has no admin self-signup option.
- Shopkeeper registration and admin approval were tested. A bug that sent an approved Supabase shopkeeper back to onboarding was fixed locally by persisting the approved shop ID with the local onboarding request and restoring it at login. A regression test covers approval, sign-out/restart, and shopkeeper login.
- Operational shops, onboarding requests, inventory, orders, and cash data remain local in SharedPreferences. Shop approvals are not shared across devices, and shop names/orders are not being written to Supabase tables.
- Phase 7.1 `master_product_images` and Phase 7.2 product-image-storage migration files exist, but the user has not confirmed executing those SQL files. Do not assume those migrations are applied.
- The current `is_admin()` helper accepts admin access if either `profiles.role = 'admin'` or an active `user_roles` grant exists. Keep both consistent during grant/revocation; production hardening should make the role source of truth and revocation behavior explicit.

## Current code/worktree status

- Last checked branch: `main`, at `c2a4d93` (`OTP wokring`), tracking `origin/main`. The worktree has uncommitted changes; do not assume they are committed or pushed.
- Recent local changes include Phase 7.2.1 auth modernisation, the approved-shop association fix, and the delivered-order rating layout fix.
- Shop approval/auth and operational-persistence regression tests passed. Targeted analysis of `order_delivered_screen.dart` reported no issues.
- The delivered-order rating prompt now reads `Rate this order`; its five stars are centered on a separate row to avoid narrow-screen horizontal overflow.
- Re-run focused Flutter tests/analyze after changes. Do not launch the app unless requested; the user often builds/runs it on their own phone.

## Next requested feature: Shopkeeper order management

The user wants ChatGPT to understand this backlog and create a precise, copy-ready Google AI Studio implementation prompt. This section records requirements; **do not implement these features as part of updating this brief**.

### Current state to preserve

- Shopkeeper tasks are split across `shopkeeper_review_screen.dart` (incoming/review), `shopkeeper_packing_screen.dart` (packing/delivery), and `shop_cash_history_screen.dart` (closed/cancelled/cash summary). There is no single complete shopkeeper order-history experience.
- Customers already have `order_receipt_screen.dart`, which shows detailed order information and supports closed/cancelled orders. Reuse its data/display patterns when appropriate, but make shopkeeper history read-only where fulfillment actions are no longer valid.
- `OrderStatus` values are `placed`, `reviewing`, `missingItemAlert`, `packing`, `outForDelivery`, `delivered`, `closed`, and `cancelled`. `closed` and `cancelled` are terminal; the other statuses are considered active.
- The order model already includes item lines, status, status history, delivery rating, missing-item/substitution choices, COD/Khata, cash-collected state, adjusted totals, and timestamps. Inspect existing fields before adding duplicates.
- Operational data is local. Keep this feature on the existing repository/local persistence; do not migrate orders to Supabase or run SQL for this request.

### Requested experience

1. Give shopkeepers one clear way to see **all orders for their shop**, including active/current, delivered, closed, and cancelled orders—not just incoming, packing, or cash-history subsets.
2. Add status filters: All, Active/Current, Closed, Cancelled, and individual statuses where the UI can support them cleanly. Counts and empty states should reflect the selected filter.
3. Let the shopkeeper open every order, including closed and cancelled ones, and see complete customer-style item details: product, quantity, price/total, removed or missing items, accepted substitutes/customer choices, issue details, rating, payment/cash status, timestamps, and status timeline when available. Do not show invalid fulfillment actions on terminal orders.
4. Show ratings and missing-item information in list/detail views wherever the model has those values, including historical and cancelled orders.
5. Hide the displayed `#PC-xxx` / `orderCode` from shopkeeper-facing UI; the user finds it confusing and does not want it displayed. Keep stable internal identifiers for routing and persistence. Do not alter customer-facing receipts or stored IDs unless separately requested.
6. Remove the **Export Daily Cash Summary** CSV action/dialog from the shopkeeper UI. Locate all call sites first; do not delete unrelated CSV migration/export utilities unless genuinely unused and in scope.
7. Add an overall shop-income summary and improve the shopkeeper UI where practical. Inspect `paymentMethod`, `cashCollected`, `adjustedTotal`, `closedAt`, and current cash-history calculations. Exclude cancelled orders and clearly distinguish completed sales, COD cash actually collected, Khata totals, and pending COD cash; avoid misleading or double-counted income.
8. Keep the implementation focused and mobile-responsive. Preserve order review, packing, barcode scanning, missing-item handling, delivery, customer, and admin behavior.

### Acceptance criteria for the future AI Studio prompt

- Shopkeepers can see all shop orders and filter by the selected status.
- Every order opens a complete itemized detail view, including closed/cancelled orders, ratings, missing-item decisions, and timeline data when present.
- No `#PC-xxx` code is visible in shopkeeper-facing order UI.
- The CSV export action/dialog is removed from the shopkeeper UI.
- Income totals have clear definitions, exclude cancelled orders, and do not report uncollected COD as collected cash.
- Lifecycle actions remain available only for statuses where they are valid.
- Data persists through the existing local operational data source.
- AI Studio inspects current screens, repository, order model, and tests first; adds focused tests for status filtering, historical-order details, and income edge cases; and reports files changed and validation commands.

## Important guardrails for generated implementation prompts

- Do not put a Supabase `service_role` key or other secret in Flutter code, prompts, generated assets, or client builds. Only publishable/anon keys may be used by the client, with strict RLS.
- Do not expose or fabricate a real Supabase OTP. The client cannot choose or retrieve the generated OTP; Supabase must send it and the user enters it. Fixed `123456` is for local demo only.
- Do not treat local operational data as Supabase data or claim a local shop/order appears in a Supabase table.
- Do not migrate operational data or alter `master_products` as part of the shopkeeper-order feature.
- Preserve existing user flows and local persistence unless the requested change explicitly affects them.
- SQL files are not applied by code generation. Separate proposal, review, staging validation, backup, and production execution steps.
- Avoid collecting or printing real user emails, OTPs, tokens, secret keys, or other sensitive values in logs or generated documentation.

## Useful project references

- `README.md` — setup and app feature overview.
- `PHASE_5B_MIGRATION_AND_SECURITY_REPORT.md` — operational migration gaps, data-integrity findings, and production security checklist.
- `phase6_auth_role_schema_proposed.sql` — Phase 6A auth/profile/RLS SQL reported as applied by the user.
- `test/phase6a_supabase_auth_test.dart` — auth-mode and OTP behavior tests.
- `lib/screens/shopkeeper_review_screen.dart`, `lib/screens/shopkeeper_packing_screen.dart`, `lib/screens/shop_cash_history_screen.dart` — current shopkeeper order/cash screens.
- `lib/screens/order_receipt_screen.dart` — customer order detail reference, supports closed/cancelled orders.
- `lib/models/models.dart` — order/status/item/rating data models.
- `lib/services/purchoony_repository.dart` — order lifecycle and repository logic.
