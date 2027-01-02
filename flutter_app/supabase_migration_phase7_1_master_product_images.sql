-- =============================================================================
-- PURCHOONY / MUHALLAMART — PHASE 7.1 MIGRATION
-- Master Product Database Enhancement: Multiple Product Images
-- =============================================================================
-- TARGET: Purchoony2.0 Supabase project (review & execute manually in SQL Editor).
--
-- FEATURES:
--   1. Creates `public.master_product_images` (1:N with `public.master_products`).
--   2. Enforces at most ONE primary image per product (partial unique index).
--   3. Prevents duplicate identical `(master_product_id, image_url)` records.
--   4. Adds deterministic retrieval index (`display_order`, `is_primary`, `created_at`, `id`).
--   5. Keeps `updated_at` current via trigger (consistent with Phase 6 conventions).
--   6. Migrates existing non-empty `public.master_products.image_url` values safely
--      and idempotently into `public.master_product_images` as primary images.
--   7. Preserves `public.master_products.image_url` (NO columns dropped).
--   8. Enables strict least-privilege RLS:
--      - Read-only SELECT for active master products (no customer/shopkeeper writes).
--      - Optional admin-only write policy enabled automatically if `public.is_admin()` exists.
-- =============================================================================

begin;

create extension if not exists "pgcrypto";

-- -----------------------------------------------------------------------------
-- 1. Create `public.master_product_images`
-- -----------------------------------------------------------------------------
create table if not exists public.master_product_images (
  id uuid primary key default gen_random_uuid(),
  master_product_id uuid not null references public.master_products (id) on delete cascade,
  image_url text not null check (length(btrim(image_url)) > 0),
  display_order integer not null default 0 check (display_order >= 0),
  is_primary boolean not null default false,
  alt_text text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.master_product_images is
  'Ordered gallery photographs associated with public.master_products. '
  'At most one row per master_product_id may have is_primary = true.';
comment on column public.master_product_images.image_url is
  'Public HTTP(S) URL or Supabase Storage object reference for the product photo.';
comment on column public.master_product_images.display_order is
  'Zero-based deterministic display order (ascending).';
comment on column public.master_product_images.is_primary is
  'True for the designated cover photo (at most one per master product).';

-- -----------------------------------------------------------------------------
-- 2. Constraints & Indexes for Integrity and Deterministic Retrieval
-- -----------------------------------------------------------------------------

-- Database-level safeguard: at most ONE primary image per master product.
create unique index if not exists uq_master_product_images_one_primary
  on public.master_product_images (master_product_id)
  where is_primary = true;

-- Idempotency safeguard: prevent duplicate identical URLs on the same product.
create unique index if not exists uq_master_product_images_product_url
  on public.master_product_images (master_product_id, image_url);

-- Deterministic gallery ordering index:
-- ORDER BY display_order ASC, is_primary DESC, created_at ASC, id ASC
create index if not exists idx_master_product_images_product_order
  on public.master_product_images (master_product_id, display_order asc, is_primary desc, created_at asc, id asc);

-- Fast primary-image lookup index for product cards and catalogue lists.
create index if not exists idx_master_product_images_primary_lookup
  on public.master_product_images (master_product_id, is_primary desc, display_order asc);

-- -----------------------------------------------------------------------------
-- 3. `updated_at` Trigger (idempotent, matches Phase 6 naming convention)
-- -----------------------------------------------------------------------------
create or replace function public.touch_master_product_images_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_master_product_images_updated_at on public.master_product_images;
create trigger trg_master_product_images_updated_at
  before update on public.master_product_images
  for each row
  execute function public.touch_master_product_images_updated_at();

-- -----------------------------------------------------------------------------
-- 4. Backward-Compatible Data Migration (preserves `master_products.image_url`)
-- -----------------------------------------------------------------------------
-- Inserts existing non-empty, non-placeholder `image_url` values from
-- `public.master_products` into `public.master_product_images` with:
--   display_order = 0, is_primary = true, alt_text = master_products.name
-- Safe to re-run: skips products that already have a primary image OR already
-- contain the same `(master_product_id, image_url)`.
insert into public.master_product_images (
  master_product_id,
  image_url,
  display_order,
  is_primary,
  alt_text
)
select
  mp.id,
  btrim(mp.image_url),
  0,
  true,
  nullif(btrim(mp.name), '')
from public.master_products mp
where mp.image_url is not null
  and length(btrim(mp.image_url)) > 0
  and mp.image_url not ilike '%YOUR_PROJECT_REF%'
  and not exists (
    select 1
    from public.master_product_images existing
    where existing.master_product_id = mp.id
      and (
        existing.is_primary = true
        or existing.image_url = btrim(mp.image_url)
      )
  );

-- -----------------------------------------------------------------------------
-- 5. Row-Level Security (RLS) Policies
-- -----------------------------------------------------------------------------
alter table public.master_product_images enable row level security;

-- Read-only SELECT policy:
-- - If `public.master_products.is_active` exists (live Purchoony2.0 schema),
--   restrict reads to images belonging to active master products for both
--   `anon` and `authenticated` roles (matching read-only catalogue access).
-- - Otherwise (legacy baseline schema without `is_active`), allow SELECT for
--   `authenticated` users only.
drop policy if exists master_product_images_select_active on public.master_product_images;
drop policy if exists master_product_images_select_authenticated on public.master_product_images;

do $$
begin
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'master_products'
      and column_name = 'is_active'
  ) then
    create policy master_product_images_select_active
      on public.master_product_images
      for select
      to anon, authenticated
      using (
        exists (
          select 1
          from public.master_products mp
          where mp.id = master_product_images.master_product_id
            and mp.is_active = true
        )
      );
  else
    create policy master_product_images_select_authenticated
      on public.master_product_images
      for select
      to authenticated
      using (true);
  end if;
end $$;

-- No INSERT / UPDATE / DELETE policies are granted to `anon`, customers, or
-- shopkeepers. Server-side `service_role` bypasses RLS.
-- If Phase 6A's `public.is_admin()` helper exists, grant write access ONLY to
-- verified platform admins.
drop policy if exists master_product_images_admin_manage on public.master_product_images;

do $$
begin
  if exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'is_admin'
      and pg_get_function_identity_arguments(p.oid) = ''
  ) then
    create policy master_product_images_admin_manage
      on public.master_product_images
      for all
      to authenticated
      using (public.is_admin())
      with check (public.is_admin());
  end if;
end $$;

commit;

-- =============================================================================
-- 6. VERIFICATION QUERIES (READ-ONLY)
-- =============================================================================
-- -- Confirm table and migrated row count:
-- select count(*) as migrated_images from public.master_product_images;
--
-- -- Confirm products with non-empty legacy image_url that were migrated:
-- select
--   mp.id,
--   mp.name,
--   mp.image_url as legacy_image_url,
--   mpi.id as migrated_image_id,
--   mpi.display_order,
--   mpi.is_primary
-- from public.master_products mp
-- left join public.master_product_images mpi
--   on mpi.master_product_id = mp.id and mpi.is_primary = true
-- where mp.image_url is not null and length(btrim(mp.image_url)) > 0
-- limit 25;
--
-- -- Confirm at most ONE primary image exists per product (must return 0 rows):
-- select master_product_id, count(*) as primary_count
-- from public.master_product_images
-- where is_primary = true
-- group by master_product_id
-- having count(*) > 1;
--
-- -- Confirm RLS is enabled and policies match expectations:
-- select tablename, rowsecurity
-- from pg_tables
-- where schemaname = 'public' and tablename = 'master_product_images';
--
-- select schemaname, tablename, policyname, cmd, roles
-- from pg_policies
-- where schemaname = 'public' and tablename = 'master_product_images';

-- =============================================================================
-- 7. ROLLBACK SCRIPT (REFERENCE ONLY — DOES NOT TOUCH master_products.image_url)
-- =============================================================================
-- begin;
-- drop trigger if exists trg_master_product_images_updated_at on public.master_product_images;
-- drop table if exists public.master_product_images;
-- drop function if exists public.touch_master_product_images_updated_at();
-- commit;
