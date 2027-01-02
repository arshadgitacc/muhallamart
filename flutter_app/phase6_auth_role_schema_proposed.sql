-- =============================================================================
-- PURCHOONY / MUHALLAMART — PHASE 6A PROPOSED AUTH & ROLE ARCHITECTURE SQL
-- =============================================================================
-- STATUS: REFERENCE PROPOSAL ONLY — DO NOT EXECUTE AUTOMATICALLY.
-- TARGET: Purchoony2.0 Supabase project (after manual review & backup).
--
-- SCOPE:
--   - Supabase Auth integration (`auth.users`)
--   - `public.profiles` (canonical user profile + authoritative `role`)
--   - `public.user_roles` (server-managed RBAC audit ledger)
--   - `public.legacy_identity_map` (explicit future UUID mapping for local data)
--   - Security-definer helper functions (`is_admin()`, `current_app_role()`)
--   - Triggers preventing client-side admin signup & role self-escalation
--   - Row-Level Security (RLS) policies
--   - Safe server-side Admin provisioning instructions
--   - Verification queries & rollback script
--
-- EXPLICITLY OUT OF SCOPE (NOT TOUCHED):
--   - `public.master_products` (read-only master catalogue — untouched)
--   - Operational tables (`shops`, `orders`, `order_items`, `shop_inventory`, etc.)
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Role Enum (idempotent)
-- -----------------------------------------------------------------------------
do $$
begin
  if not exists (
    select 1
    from pg_type t
    join pg_namespace n on n.oid = t.typnamespace
    where t.typname = 'app_role' and n.nspname = 'public'
  ) then
    create type public.app_role as enum ('customer', 'shopkeeper', 'admin');
  end if;
end $$;

-- -----------------------------------------------------------------------------
-- 2. Profiles Table (1:1 with auth.users)
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null unique,
  email_verified boolean not null default false,
  full_name text not null default '',
  phone text not null default '',
  area_colony text not null default '',
  -- Authoritative role used for RBAC. Clients may NEVER set this to 'admin'
  -- or elevate an existing role via PostgREST.
  role public.app_role not null default 'customer',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_profiles_role on public.profiles (role);
create index if not exists idx_profiles_email_lower on public.profiles (lower(email));

-- -----------------------------------------------------------------------------
-- 3. Server-Managed RBAC Role Audit Table
-- -----------------------------------------------------------------------------
create table if not exists public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  role public.app_role not null,
  granted_by uuid references auth.users (id) on delete set null,
  granted_reason text not null default '',
  granted_at timestamptz not null default now(),
  revoked_at timestamptz,
  unique (user_id, role)
);

create index if not exists idx_user_roles_active
  on public.user_roles (user_id, role)
  where revoked_at is null;

-- -----------------------------------------------------------------------------
-- 4. Optional Legacy Local Identity Mapping (NO auto-link by email)
-- -----------------------------------------------------------------------------
create table if not exists public.legacy_identity_map (
  legacy_local_id text primary key,
  supabase_user_id uuid not null unique references auth.users (id) on delete cascade,
  verified_by uuid references auth.users (id) on delete set null,
  linked_at timestamptz not null default now(),
  notes text not null default ''
);

-- -----------------------------------------------------------------------------
-- 5. Helper Functions (SECURITY DEFINER + locked search_path)
-- -----------------------------------------------------------------------------
create or replace function public.current_app_role()
returns public.app_role
language sql
stable
security definer
set search_path = public
as $$
  select p.role
  from public.profiles p
  where p.id = auth.uid()
  limit 1;
$$;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin'
      and p.email_verified = true
  )
  or exists (
    select 1
    from public.user_roles ur
    where ur.user_id = auth.uid()
      and ur.role = 'admin'
      and ur.revoked_at is null
  );
$$;

revoke all on function public.current_app_role() from public;
revoke all on function public.is_admin() from public;
grant execute on function public.current_app_role() to authenticated;
grant execute on function public.is_admin() to authenticated;

-- -----------------------------------------------------------------------------
-- 6. Triggers: Safe Auto-Profile Creation & Anti-Escalation Guards
-- -----------------------------------------------------------------------------

-- Keeps `updated_at` current on profile updates.
create or replace function public.touch_profiles_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row
  execute function public.touch_profiles_updated_at();

-- Auto-create `public.profiles` when a new `auth.users` row is inserted.
-- CRITICAL: NEVER honors `raw_user_meta_data->>'role' = 'admin'`.
-- Only 'customer' or 'shopkeeper' are allowed at signup; anything else falls
-- back to 'customer'.
create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  requested_role text;
  safe_role public.app_role;
begin
  requested_role := lower(coalesce(new.raw_user_meta_data->>'role', 'customer'));
  if requested_role = 'shopkeeper' then
    safe_role := 'shopkeeper';
  else
    -- Explicitly coerce 'admin' and any unknown values to 'customer'.
    safe_role := 'customer';
  end if;

  insert into public.profiles (
    id,
    email,
    email_verified,
    full_name,
    phone,
    area_colony,
    role
  )
  values (
    new.id,
    lower(coalesce(new.email, '')),
    new.email_confirmed_at is not null,
    coalesce(new.raw_user_meta_data->>'full_name', ''),
    coalesce(new.raw_user_meta_data->>'phone', ''),
    coalesce(new.raw_user_meta_data->>'area_colony', ''),
    safe_role
  )
  on conflict (id) do update set
    email = excluded.email,
    email_verified = excluded.email_verified,
    updated_at = now();

  return new;
end;
$$;

drop trigger if exists trg_on_auth_user_created on auth.users;
create trigger trg_on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_auth_user();

-- Keep `email_verified` synced when a user verifies email OTP.
create or replace function public.handle_auth_user_email_confirmed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.email_confirmed_at is distinct from old.email_confirmed_at then
    update public.profiles
    set
      email_verified = (new.email_confirmed_at is not null),
      updated_at = now()
    where id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_on_auth_user_confirmed on auth.users;
create trigger trg_on_auth_user_confirmed
  after update of email_confirmed_at on auth.users
  for each row
  execute function public.handle_auth_user_email_confirmed();

-- Prevent non-admin/client JWT sessions from inserting or updating `role = 'admin'`
-- or changing their existing role on `public.profiles`.
create or replace function public.prevent_profile_role_escalation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  jwt_role text := coalesce(current_setting('request.jwt.claim.role', true), '');
begin
  -- Allow trusted server-side SQL Editor / postgres / service_role operations.
  if jwt_role = 'service_role' or current_user in ('postgres', 'supabase_admin') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.role = 'admin' then
      raise exception 'Admin role cannot be self-assigned.';
    end if;
  elsif tg_op = 'UPDATE' then
    if new.role is distinct from old.role then
      raise exception 'Profile role cannot be modified by client requests.';
    end if;
    if new.email is distinct from old.email then
      raise exception 'Profile email is managed by Supabase Auth.';
    end if;
    if new.email_verified is distinct from old.email_verified then
      raise exception 'email_verified is managed by Supabase Auth.';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_prevent_profile_role_escalation on public.profiles;
create trigger trg_prevent_profile_role_escalation
  before insert or update on public.profiles
  for each row
  execute function public.prevent_profile_role_escalation();

-- -----------------------------------------------------------------------------
-- 7. Row-Level Security (RLS)
-- -----------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.legacy_identity_map enable row level security;

-- Force RLS even for table owners where appropriate (service_role bypasses RLS).
alter table public.profiles force row level security;
alter table public.user_roles force row level security;
alter table public.legacy_identity_map force row level security;

-- Profiles policies
drop policy if exists profiles_select_own_or_admin on public.profiles;
create policy profiles_select_own_or_admin
  on public.profiles
  for select
  to authenticated
  using (id = auth.uid() or public.is_admin());

drop policy if exists profiles_insert_self_non_admin on public.profiles;
create policy profiles_insert_self_non_admin
  on public.profiles
  for insert
  to authenticated
  with check (
    id = auth.uid()
    and role in ('customer', 'shopkeeper')
  );

drop policy if exists profiles_update_own_safe on public.profiles;
create policy profiles_update_own_safe
  on public.profiles
  for update
  to authenticated
  using (id = auth.uid())
  with check (
    id = auth.uid()
    and role = (select p.role from public.profiles p where p.id = auth.uid())
  );

-- user_roles policies: read own roles or all roles if admin; writes ONLY via server/service_role
drop policy if exists user_roles_select_own_or_admin on public.user_roles;
create policy user_roles_select_own_or_admin
  on public.user_roles
  for select
  to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- legacy_identity_map policies: admin-only read; writes ONLY via server/service_role
drop policy if exists legacy_identity_map_admin_select on public.legacy_identity_map;
create policy legacy_identity_map_admin_select
  on public.legacy_identity_map
  for select
  to authenticated
  using (public.is_admin());

commit;

-- =============================================================================
-- 8. SAFE SERVER-SIDE ADMIN PROVISIONING (RUN MANUALLY IN SQL EDITOR ONLY)
-- =============================================================================
-- Never embed service_role keys or admin auto-promotion in Flutter code.
-- After the designated admin signs in ONCE via real Supabase Email OTP:
--
--   update public.profiles
--   set role = 'admin', updated_at = now()
--   where id = '<SUPABASE_AUTH_USER_UUID>'
--     and email_verified = true;
--
--   insert into public.user_roles (user_id, role, granted_reason)
--   values ('<SUPABASE_AUTH_USER_UUID>', 'admin', 'Initial platform admin provisioning')
--   on conflict (user_id, role) do update
--     set revoked_at = null,
--         granted_reason = excluded.granted_reason;
--
-- To revoke Admin access later:
--   update public.user_roles set revoked_at = now()
--   where user_id = '<SUPABASE_AUTH_USER_UUID>' and role = 'admin';
--   update public.profiles set role = 'customer', updated_at = now()
--   where id = '<SUPABASE_AUTH_USER_UUID>';

-- =============================================================================
-- 9. VERIFICATION QUERIES (READ-ONLY)
-- =============================================================================
-- select id, email, role, email_verified, created_at from public.profiles order by created_at desc limit 20;
-- select user_id, role, granted_at, revoked_at from public.user_roles order by granted_at desc limit 20;
-- select tablename, rowsecurity from pg_tables where schemaname = 'public' and tablename in ('profiles', 'user_roles', 'legacy_identity_map');
-- select schemaname, tablename, policyname, cmd, roles from pg_policies where schemaname = 'public' and tablename in ('profiles', 'user_roles', 'legacy_identity_map');

-- =============================================================================
-- 10. ROLLBACK SCRIPT (REFERENCE ONLY)
-- =============================================================================
-- begin;
-- drop trigger if exists trg_on_auth_user_created on auth.users;
-- drop trigger if exists trg_on_auth_user_confirmed on auth.users;
-- drop trigger if exists trg_prevent_profile_role_escalation on public.profiles;
-- drop trigger if exists trg_profiles_updated_at on public.profiles;
-- drop table if exists public.legacy_identity_map;
-- drop table if exists public.user_roles;
-- drop table if exists public.profiles;
-- drop function if exists public.handle_new_auth_user();
-- drop function if exists public.handle_auth_user_email_confirmed();
-- drop function if exists public.prevent_profile_role_escalation();
-- drop function if exists public.touch_profiles_updated_at();
-- drop function if exists public.is_admin();
-- drop function if exists public.current_app_role();
-- drop type if exists public.app_role;
-- commit;
