-- =============================================================================
-- PURCHOONY / MUHALLAMART — PHASE 7.2 MIGRATION
-- Supabase Storage Bucket, RLS Policies & Atomic Image Management RPCs
-- =============================================================================
-- TARGET: Purchoony2.0 Supabase project (review & execute manually in SQL Editor).
--
-- PREREQUISITES:
--   1. Phase 6A (`phase6_auth_role_schema_proposed.sql`) providing `public.is_admin()`
--      is required BEFORE admin write policies and RPCs will authorize uploads,
--      reordering, primary switching, or deletion from the Flutter app.
--   2. Phase 7.1 (`supabase_migration_phase7_1_master_product_images.sql`) creating
--      `public.master_product_images` and `uq_master_product_images_one_primary`.
--
-- WHAT THIS SCRIPT CREATES:
--   1. Public-read Storage bucket `product-images` (5 MB limit, JPEG/PNG/WebP only).
--   2. Least-privilege RLS policies on `storage.objects`:
--      - SELECT: public read for `bucket_id = 'product-images'`.
--      - INSERT / UPDATE / DELETE: ONLY verified admins (`public.is_admin()`).
--        Never granted to `anon`, customers, or shopkeepers.
--   3. Ensures `public.master_product_images` admin write policy exists when
--      `public.is_admin()` is installed (never modifies `master_products.image_url`).
--   4. Atomic SECURITY DEFINER RPC functions (all verify `public.is_admin()`):
--      - `public.set_primary_master_product_image(uuid, uuid)`
--      - `public.reorder_master_product_images(uuid, uuid[])`
--      - `public.delete_master_product_image_safe(uuid, uuid)`
--
-- STORAGE PATH CONVENTION (bucket: `product-images`):
--   {master_product_id}/{timestamp_ms}_{seq}_{sha256_prefix12}.{ext}
--   Example full URI:
--   https://<project>.supabase.co/storage/v1/object/public/product-images/<product-uuid>/1735780000000_0_a1b2c3d4e5f6.jpg
-- =============================================================================

begin;

-- -----------------------------------------------------------------------------
-- 1. Create / Configure `product-images` Storage Bucket (idempotent)
-- -----------------------------------------------------------------------------
insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'product-images',
  'product-images',
  true,
  5242880, -- 5 MB
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- -----------------------------------------------------------------------------
-- 2. Storage Object RLS Policies (`storage.objects`)
-- -----------------------------------------------------------------------------
-- Note: `storage.objects` already has RLS enabled by default in Supabase.
-- Always scope policies explicitly to `bucket_id = 'product-images'`.

drop policy if exists product_images_public_read on storage.objects;
create policy product_images_public_read
  on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'product-images');

drop policy if exists product_images_admin_insert on storage.objects;
drop policy if exists product_images_admin_update on storage.objects;
drop policy if exists product_images_admin_delete on storage.objects;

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
    -- Admin INSERT: must target `product-images` bucket and a non-empty folder prefix.
    create policy product_images_admin_insert
      on storage.objects
      for insert
      to authenticated
      with check (
        bucket_id = 'product-images'
        and public.is_admin()
        and array_length(storage.foldername(name), 1) >= 1
        and position('..' in name) = 0
      );

    create policy product_images_admin_update
      on storage.objects
      for update
      to authenticated
      using (bucket_id = 'product-images' and public.is_admin())
      with check (
        bucket_id = 'product-images'
        and public.is_admin()
        and array_length(storage.foldername(name), 1) >= 1
        and position('..' in name) = 0
      );

    create policy product_images_admin_delete
      on storage.objects
      for delete
      to authenticated
      using (bucket_id = 'product-images' and public.is_admin());

    -- Ensure Phase 7.1 table policy is also present if Phase 6A was applied later.
    drop policy if exists master_product_images_admin_manage on public.master_product_images;
    create policy master_product_images_admin_manage
      on public.master_product_images
      for all
      to authenticated
      using (public.is_admin())
      with check (public.is_admin());
  else
    raise notice 'Phase 6A helper public.is_admin() not found. Skipping admin Storage/DB write policies; apply phase6_auth_role_schema_proposed.sql first and re-run this migration.';
  end if;
end $$;

-- -----------------------------------------------------------------------------
-- 3. Atomic RPC Functions for Primary Switch, Reordering & Safe Deletion
-- -----------------------------------------------------------------------------
-- Created conditionally only when `public.is_admin()` exists so this migration
-- remains safe on databases where Phase 6A has not yet been executed.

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
    -- 3a. Atomically switch the primary image for a master product.
    execute $fn$
      create or replace function public.set_primary_master_product_image(
        p_master_product_id uuid,
        p_image_id uuid
      )
      returns setof public.master_product_images
      language plpgsql
      security definer
      set search_path = public
      as $body$
      begin
        if not public.is_admin() then
          raise exception 'Admin authorization required.' using errcode = '42501';
        end if;

        if not exists (
          select 1
          from public.master_product_images
          where id = p_image_id
            and master_product_id = p_master_product_id
        ) then
          raise exception 'Image % does not belong to product %.', p_image_id, p_master_product_id
            using errcode = 'P0002';
        end if;

        -- Lock product's image rows to serialize concurrent primary switches.
        perform 1
        from public.master_product_images
        where master_product_id = p_master_product_id
        for update;

        -- Clear previous primary FIRST to satisfy uq_master_product_images_one_primary.
        update public.master_product_images
        set is_primary = false, updated_at = now()
        where master_product_id = p_master_product_id
          and is_primary = true
          and id <> p_image_id;

        -- Promote requested image within the same transaction.
        update public.master_product_images
        set is_primary = true, updated_at = now()
        where id = p_image_id
          and master_product_id = p_master_product_id;

        return query
        select *
        from public.master_product_images
        where master_product_id = p_master_product_id
        order by display_order asc, is_primary desc, created_at asc, id asc;
      end;
      $body$;
    $fn$;

    revoke all on function public.set_primary_master_product_image(uuid, uuid) from public;
    grant execute on function public.set_primary_master_product_image(uuid, uuid) to authenticated;

    -- 3b. Atomically persist deterministic `display_order` values.
    execute $fn$
      create or replace function public.reorder_master_product_images(
        p_master_product_id uuid,
        p_ordered_image_ids uuid[]
      )
      returns setof public.master_product_images
      language plpgsql
      security definer
      set search_path = public
      as $body$
      declare
        v_id uuid;
        v_order integer := 0;
        v_total integer;
        v_matched integer;
      begin
        if not public.is_admin() then
          raise exception 'Admin authorization required.' using errcode = '42501';
        end if;

        if p_ordered_image_ids is null or array_length(p_ordered_image_ids, 1) is null then
          raise exception 'Ordered image ID list cannot be empty.' using errcode = '22023';
        end if;

        -- Lock rows for this product.
        perform 1
        from public.master_product_images
        where master_product_id = p_master_product_id
        for update;

        -- Ensure no duplicate IDs were provided.
        select count(distinct x) into v_matched
        from unnest(p_ordered_image_ids) as x;
        if v_matched <> array_length(p_ordered_image_ids, 1) then
          raise exception 'Duplicate image IDs in reorder list.' using errcode = '22023';
        end if;

        -- Ensure every ID belongs to `p_master_product_id`.
        select count(*) into v_total
        from public.master_product_images
        where master_product_id = p_master_product_id
          and id = any(p_ordered_image_ids);
        if v_total <> array_length(p_ordered_image_ids, 1) then
          raise exception 'One or more image IDs do not belong to product %.', p_master_product_id
            using errcode = 'P0002';
        end if;

        foreach v_id in array p_ordered_image_ids loop
          update public.master_product_images
          set display_order = v_order, updated_at = now()
          where id = v_id
            and master_product_id = p_master_product_id;
          v_order := v_order + 1;
        end loop;

        return query
        select *
        from public.master_product_images
        where master_product_id = p_master_product_id
        order by display_order asc, is_primary desc, created_at asc, id asc;
      end;
      $body$;
    $fn$;

    revoke all on function public.reorder_master_product_images(uuid, uuid[]) from public;
    grant execute on function public.reorder_master_product_images(uuid, uuid[]) to authenticated;

    -- 3c. Atomically delete a product image and promote next primary if needed.
    execute $fn$
      create or replace function public.delete_master_product_image_safe(
        p_master_product_id uuid,
        p_image_id uuid
      )
      returns table (
        deleted_id uuid,
        deleted_image_url text,
        was_primary boolean,
        promoted_primary_id uuid
      )
      language plpgsql
      security definer
      set search_path = public
      as $body$
      declare
        v_url text;
        v_was_primary boolean;
        v_promoted uuid;
      begin
        if not public.is_admin() then
          raise exception 'Admin authorization required.' using errcode = '42501';
        end if;

        perform 1
        from public.master_product_images
        where master_product_id = p_master_product_id
        for update;

        select image_url, is_primary
          into v_url, v_was_primary
        from public.master_product_images
        where id = p_image_id
          and master_product_id = p_master_product_id;

        if not found then
          raise exception 'Image % does not belong to product %.', p_image_id, p_master_product_id
            using errcode = 'P0002';
        end if;

        delete from public.master_product_images
        where id = p_image_id
          and master_product_id = p_master_product_id;

        v_promoted := null;
        if v_was_primary then
          select id into v_promoted
          from public.master_product_images
          where master_product_id = p_master_product_id
          order by display_order asc, is_primary desc, created_at asc, id asc
          limit 1;

          if v_promoted is not null then
            update public.master_product_images
            set is_primary = true, updated_at = now()
            where id = v_promoted
              and master_product_id = p_master_product_id;
          end if;
        end if;

        return query select p_image_id, v_url, v_was_primary, v_promoted;
      end;
      $body$;
    $fn$;

    revoke all on function public.delete_master_product_image_safe(uuid, uuid) from public;
    grant execute on function public.delete_master_product_image_safe(uuid, uuid) to authenticated;
  end if;
end $$;

commit;

-- =============================================================================
-- 4. DASHBOARD MANUAL SETUP ALTERNATIVE (IF NOT USING SQL FOR BUCKET)
-- =============================================================================
-- 1. Open Supabase Dashboard -> Storage -> New bucket
-- 2. Name: `product-images`
-- 3. Public bucket: ON (read-only catalogue viewing)
-- 4. File size limit: 5 MB (5242880 bytes)
-- 5. Allowed MIME types: image/jpeg, image/png, image/webp
-- 6. Then run Sections 2 & 3 above in SQL Editor (after Phase 6A `public.is_admin()`).

-- =============================================================================
-- 5. VERIFICATION QUERIES (READ-ONLY)
-- =============================================================================
-- select id, name, public, file_size_limit, allowed_mime_types
-- from storage.buckets
-- where id = 'product-images';
--
-- select policyname, cmd, roles
-- from pg_policies
-- where schemaname = 'storage'
--   and tablename = 'objects'
--   and policyname like 'product_images_%';
--
-- select proname, prosecdef
-- from pg_proc p
-- join pg_namespace n on n.oid = p.pronamespace
-- where n.nspname = 'public'
--   and proname in (
--     'set_primary_master_product_image',
--     'reorder_master_product_images',
--     'delete_master_product_image_safe'
--   );

-- =============================================================================
-- 6. ROLLBACK SCRIPT (REFERENCE ONLY — DOES NOT TOUCH master_products.image_url)
-- =============================================================================
-- begin;
-- drop function if exists public.delete_master_product_image_safe(uuid, uuid);
-- drop function if exists public.reorder_master_product_images(uuid, uuid[]);
-- drop function if exists public.set_primary_master_product_image(uuid, uuid);
-- drop policy if exists product_images_admin_delete on storage.objects;
-- drop policy if exists product_images_admin_update on storage.objects;
-- drop policy if exists product_images_admin_insert on storage.objects;
-- drop policy if exists product_images_public_read on storage.objects;
-- -- Note: delete objects from bucket `product-images` in Dashboard before dropping bucket.
-- commit;
