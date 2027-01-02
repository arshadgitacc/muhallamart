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

Use the OTP Supabase sends in real-auth mode; `123456` is only the local demo OTP and cannot verify a real Supabase user. The user is currently choosing local demo mode while email OTP delivery is being configured.

## Architecture and data boundaries

- `PurchoonyRepository` is the shared app state and business-logic layer.
- Authentication is abstracted behind `AuthDataSource`, with local-demo and Supabase-auth implementations. Supabase auth is only selected when explicitly enabled and configured.
- `OperationalDataSource` currently persists shops, inventory, carts, orders, and related operational state locally through SharedPreferences. The operational data migration to Supabase has not been completed.
- The catalogue can read active products from the existing `public.master_products` table through a read-only data source. Do not assume the operational tables are live in Supabase.
- The catalogue's live schema differs from the legacy schema; use existing catalogue adapters/models and the Phase 5B migration/security report as context before proposing schema changes.
- Keep client-side roles untrusted. In Supabase mode, the backend profile is authoritative; never grant admin based on an email, user metadata, local storage, or client-supplied role.

## Current authentication and Supabase status

- Phase 6A code adds passwordless email OTP auth, session restoration/events, profile hydration, and authoritative backend role resolution. Local demo auth remains available only in development and uses fixed OTP `123456`.
- Supabase project SQL for Phase 6A was run by the user. The user reported successful creation of `public.profiles`, `public.user_roles`, and `public.legacy_identity_map`; all three have RLS enabled and forced. Existing `public.master_products` also has RLS enabled, and was not changed by the Phase 6A script.
- The user confirmed a customer account was created and verified. Its profile had `role = 'customer'` and `email_verified = true`.
- The current email template sent a confirmation link rather than a visible OTP. Configure Supabase **Authentication → Email Templates** to include `{{ .Token }}` in the relevant signup/magic-link templates before relying on in-app code entry. Previously sent emails will not be changed.
- A new shopkeeper test account has not yet been confirmed.
- The SQL file `phase6_auth_role_schema_proposed.sql` is now applied according to the user's report; it should no longer be described as merely unapplied. Do not rerun or modify the live schema casually. Review and test any new SQL before execution.
- The user was advised that admin provisioning should happen only after the intended account has signed in and verified its email. Do not provision/promote admin without explicit user intent.
- Review the admin revocation semantics before production: the proposal's `is_admin()` returns true if either `profiles.role = 'admin'` or an active admin entry exists in `user_roles`. Revoking only the ledger entry does not revoke access while the profile role remains admin; both sources must be handled consistently.

## Current code/worktree status

- Branch: `main`; last known pushed commit: `417cea5` (`Harden operational data integrity`).
- Phase 6A auth changes are present locally and were uncommitted at the last repository check. Do not assume they were committed or pushed since then.
- Changed files include auth configuration, app startup, models, auth/admin screens, repository, operational source, and Supabase service. New files include `lib/services/auth_data_source.dart`, `test/phase6a_supabase_auth_test.dart`, and `phase6_auth_role_schema_proposed.sql`.
- The Phase 6A auth, Phase 5B integrity, persistence, and catalogue targeted Flutter tests passed in the previous coding session. Targeted analysis had no errors and three info-level notices. Re-run relevant checks after any changes; current worktree state may have changed.

## Important guardrails for generated implementation prompts

- Do not put a Supabase `service_role` key or other secret in Flutter code, prompts, generated assets, or client builds. Only publishable/anon keys may be used by the client, with strict RLS.
- Do not expose or fabricate a real Supabase OTP. The client cannot choose or retrieve the generated OTP; Supabase must send it and the user enters it. Fixed `123456` is for local demo only.
- Do not treat a local demo account as a real Supabase account or claim it will appear in `public.profiles`.
- Do not migrate operational data or alter `master_products` as part of an unrelated feature.
- Preserve existing user flows and local persistence unless the requested change explicitly affects them.
- SQL files are not applied by code generation. Separate proposal, review, staging validation, backup, and production execution steps.
- Avoid collecting or printing real user emails, OTPs, tokens, secret keys, or other sensitive values in logs or generated documentation.

## Useful project references

- `README.md` — setup and app feature overview.
- `PHASE_5B_MIGRATION_AND_SECURITY_REPORT.md` — operational migration gaps, data-integrity findings, and production security checklist.
- `phase6_auth_role_schema_proposed.sql` — Phase 6A auth/profile/RLS SQL reported as applied by the user.
- `test/phase6a_supabase_auth_test.dart` — auth-mode and OTP behavior tests.
