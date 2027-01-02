-- ============================================================================
-- PURCHOONY PHASE 9 — FOUNDATIONAL MARKETPLACE DATABASE & MULTI-TENANT SECURITY
-- Target: PostgreSQL / Supabase
-- Description: Adds shop_members multi-tenant membership table, hardens RLS policies
--              for multi-vendor inventory and orders isolation, and adds security helpers.
-- ============================================================================

-- 1. Shop Members (Multi-Tenant Access Control for Multi-Vendor Shops)
create table if not exists public.shop_members (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner', 'manager', 'staff')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint uq_shop_user_membership unique (shop_id, user_id)
);

create index if not exists idx_shop_members_user on public.shop_members (user_id);
create index if not exists idx_shop_members_shop on public.shop_members (shop_id);

-- Helper function: check if authenticated user is a member or owner of a shop
create or replace function public.is_shop_member(p_shop_id uuid, p_min_role text default 'staff')
returns boolean as $$
declare
  v_role text;
  v_owner_id uuid;
begin
  -- First check if user is the direct owner in public.shops
  select owner_id into v_owner_id from public.shops where id = p_shop_id;
  if v_owner_id = auth.uid() then
    return true;
  end if;

  -- Check membership table
  select role into v_role
  from public.shop_members
  where shop_id = p_shop_id and user_id = auth.uid();

  if v_role is null then
    return false;
  end if;

  if p_min_role = 'staff' then
    return true;
  elsif p_min_role = 'manager' and v_role in ('owner', 'manager') then
    return true;
  elsif p_min_role = 'owner' and v_role = 'owner' then
    return true;
  end if;

  return false;
end;
$$ language plpgsql security definer set search_path = public;

-- Backfill shop_members for existing shop owners automatically
insert into public.shop_members (shop_id, user_id, role)
select id, owner_id, 'owner'
from public.shops
where owner_id is not null
on conflict (shop_id, user_id) do update set role = 'owner';

-- Enable RLS on shop_members
alter table public.shop_members enable row level security;

-- RLS Policies for shop_members
create policy "Shop members read own shop memberships"
  on public.shop_members for select to authenticated
  using (user_id = auth.uid() or public.is_shop_member(shop_id, 'manager') or public.is_admin());

create policy "Shop owners manage shop memberships"
  on public.shop_members for all to authenticated
  using (public.is_shop_member(shop_id, 'owner') or public.is_admin())
  with check (public.is_shop_member(shop_id, 'owner') or public.is_admin());

-- Hardened RLS for shops
drop policy if exists "Owners manage own shop" on public.shops;
create policy "Owners and authorized staff manage shop"
  on public.shops for all to authenticated
  using (owner_id = auth.uid() or public.is_shop_member(id, 'staff') or public.is_admin())
  with check (owner_id = auth.uid() or public.is_shop_member(id, 'owner') or public.is_admin());

-- Hardened RLS for shop_inventory
drop policy if exists "Owners manage own stock" on public.shop_inventory;
create policy "Authorized shop staff manage inventory"
  on public.shop_inventory for all to authenticated
  using (shop_id in (select id from public.shops where owner_id = auth.uid()) or public.is_shop_member(shop_id, 'staff') or public.is_admin())
  with check (shop_id in (select id from public.shops where owner_id = auth.uid()) or public.is_shop_member(shop_id, 'manager') or public.is_admin());

-- Hardened RLS for orders and order items isolation
drop policy if exists "Participants view orders" on public.orders;
create policy "Participants view orders securely"
  on public.orders for select to authenticated
  using (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
    or public.is_shop_member(shop_id, 'staff')
    or public.is_admin()
  );

drop policy if exists "Participants update orders" on public.orders;
create policy "Participants update orders securely"
  on public.orders for update to authenticated
  using (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
    or public.is_shop_member(shop_id, 'staff')
    or public.is_admin()
  );
