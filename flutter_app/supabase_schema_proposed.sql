-- =============================================================================
-- PURCHOONY — PROPOSED PRODUCTION SUPABASE SCHEMA (Phase 5B Reference Only)
-- =============================================================================
-- DO NOT EXECUTE AUTOMATICALLY.
-- DO NOT MODIFY OR RECREATE EXISTING `public.master_products`, `categories`,
-- OR `brands` TABLES.
--
-- Verified Live `public.master_products` Columns (read-only inspection):
--   id uuid PRIMARY KEY
--   slug text
--   sku text
--   barcode_ean text (nullable)
--   category_id uuid REFERENCES public.categories(id)
--   brand_id uuid REFERENCES public.brands(id)
--   name text
--   weight_label text
--   net_weight_value numeric
--   net_weight_unit text
--   default_mrp numeric
--   default_price numeric
--   is_veg boolean
--   tagline text
--   description text
--   ingredients text
--   nutrition jsonb
--   image_url text
--   image_overlay, image_crop, texture_crop, shape, silhouette,
--   primary_color, secondary_color, accent_color, badge, is_featured,
--   default_aisle_index, default_shelf_tier, default_slot_index,
--   search_tags text[], is_active boolean, created_at, updated_at
-- =============================================================================

create extension if not exists "pgcrypto";

-- -----------------------------------------------------------------------------
-- 1. PROFILES & ROLE-BASED ACCESS CONTROL (RBAC)
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'customer' check (role in ('customer', 'shopkeeper', 'admin')),
  full_name text not null check (length(trim(full_name)) > 0),
  email text not null unique,
  email_verified boolean not null default false,
  phone text not null unique,
  area_colony text not null default '',
  default_lat double precision check (default_lat is null or (default_lat between -90 and 90)),
  default_lng double precision check (default_lng is null or (default_lng between -180 and 180)),
  location_mode text not null default 'manual' check (location_mode in ('gps', 'manual')),
  incoming_alert_sound_enabled boolean not null default true,
  order_melody_enabled boolean not null default true,
  push_notifications_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Server-side helper for admin RLS policies (avoids hardcoded email checks).
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid()
      and role = 'admin'
  );
$$;

-- -----------------------------------------------------------------------------
-- 2. CUSTOMER DELIVERY ADDRESSES
-- -----------------------------------------------------------------------------
create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  label text not null default 'Home',
  house_flat text not null check (length(trim(house_flat)) > 0),
  landmark text not null default '',
  area_colony text not null default '',
  latitude double precision check (latitude is null or (latitude between -90 and 90)),
  longitude double precision check (longitude is null or (longitude between -180 and 180)),
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 3. SHOPS & ONBOARDING REQUESTS
-- -----------------------------------------------------------------------------
create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references public.profiles(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  owner_name text not null default '',
  phone text not null,
  street_landmark text not null,
  area_colony text not null,
  walk_distance_label text not null default 'Nearby',
  latitude double precision check (latitude is null or (latitude between -90 and 90)),
  longitude double precision check (longitude is null or (longitude between -180 and 180)),
  open_time text not null default '7:00 AM',
  close_time text not null default '10:00 PM',
  min_order_amount numeric(10,2) not null default 0 check (min_order_amount >= 0),
  delivery_radius_km numeric(5,2) not null default 2.0 check (delivery_radius_km > 0),
  eta_minutes int not null default 15 check (eta_minutes > 0),
  storefront_photo text not null default '',
  categories text[] not null default '{}',
  is_open boolean not null default true,
  approval_status text not null default 'pending_approval' check (
    approval_status in ('pending_approval', 'approved', 'rejected')
  ),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.shop_onboarding_requests (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references public.profiles(id) on delete cascade,
  owner_email text not null,
  shop_name text not null check (length(trim(shop_name)) > 0),
  owner_name text not null check (length(trim(owner_name)) > 0),
  phone text not null,
  street_landmark text not null,
  area_colony text not null,
  latitude double precision check (latitude is null or (latitude between -90 and 90)),
  longitude double precision check (longitude is null or (longitude between -180 and 180)),
  open_time text not null default '7:00 AM',
  close_time text not null default '10:00 PM',
  min_order_amount numeric(10,2) not null default 0 check (min_order_amount >= 0),
  categories text[] not null default '{}',
  business_notes text not null default '',
  status text not null default 'pending_approval' check (
    status in ('pending_approval', 'approved', 'rejected')
  ),
  admin_notes text,
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Prevent non-admin users from altering approval_status or editing locked
-- coordinates once a shop has been approved.
create or replace function public.enforce_shop_approval_immutability()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    if tg_op = 'INSERT' then
      new.approval_status := 'pending_approval';
    elsif tg_op = 'UPDATE' then
      if new.approval_status <> old.approval_status then
        raise exception 'Only administrators may change shop approval_status';
      end if;
      if old.approval_status = 'approved' and (
        new.latitude is distinct from old.latitude or
        new.longitude is distinct from old.longitude
      ) then
        raise exception 'Approved shop location cannot be modified directly by the owner';
      end if;
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_shops_approval_lock on public.shops;
create trigger trg_shops_approval_lock
  before insert or update on public.shops
  for each row execute function public.enforce_shop_approval_immutability();

-- Atomic admin approval RPC (prevents duplicate shop creation).
create or replace function public.admin_approve_shop_request(
  p_request_id uuid,
  p_admin_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_req public.shop_onboarding_requests%rowtype;
  v_shop_id uuid;
begin
  if not public.is_admin() then
    raise exception 'Admin role required';
  end if;

  select * into v_req
  from public.shop_onboarding_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Onboarding request not found';
  end if;

  select id into v_shop_id from public.shops where owner_id = v_req.owner_id;
  if v_shop_id is not null then
    return v_shop_id;
  end if;

  insert into public.shops (
    owner_id, name, owner_name, phone, street_landmark, area_colony,
    latitude, longitude, open_time, close_time, min_order_amount,
    categories, approval_status
  ) values (
    v_req.owner_id, v_req.shop_name, v_req.owner_name, v_req.phone,
    v_req.street_landmark, v_req.area_colony, v_req.latitude, v_req.longitude,
    v_req.open_time, v_req.close_time, v_req.min_order_amount,
    v_req.categories, 'approved'
  ) returning id into v_shop_id;

  update public.shop_onboarding_requests
  set status = 'approved',
      admin_notes = coalesce(p_admin_notes, 'Approved by admin'),
      reviewed_by = auth.uid(),
      reviewed_at = now(),
      updated_at = now()
  where id = p_request_id;

  return v_shop_id;
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. SHOP INVENTORY (REFERENCES EXISTING READ-ONLY public.master_products(id))
-- -----------------------------------------------------------------------------
create table if not exists public.shop_inventory (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id uuid not null references public.master_products(id) on delete restrict,
  price numeric(10,2) not null check (price > 0),
  is_stocked boolean not null default false,
  is_low_stock boolean not null default false,
  is_loose_weight boolean not null default false,
  updated_at timestamptz not null default now(),
  unique (shop_id, product_id)
);

-- -----------------------------------------------------------------------------
-- 5. MULTI-SHOP CARTS & SAVED BASKETS
-- -----------------------------------------------------------------------------
create table if not exists public.cart_items (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id uuid not null references public.master_products(id) on delete restrict,
  quantity int not null check (quantity > 0),
  updated_at timestamptz not null default now(),
  unique (customer_id, shop_id, product_id),
  foreign key (shop_id, product_id) references public.shop_inventory(shop_id, product_id) on delete cascade
);

create table if not exists public.saved_baskets (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  created_at timestamptz not null default now()
);

create table if not exists public.saved_basket_items (
  id uuid primary key default gen_random_uuid(),
  basket_id uuid not null references public.saved_baskets(id) on delete cascade,
  product_id uuid not null references public.master_products(id) on delete restrict,
  product_name text not null,
  pack_size text not null default '',
  quantity int not null check (quantity > 0),
  price numeric(10,2) not null check (price >= 0)
);

-- -----------------------------------------------------------------------------
-- 6. ORDERS, ITEMS, STATUS LOGS, ISSUES (STRICT COD FOR NEW ORDERS)
-- -----------------------------------------------------------------------------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_code text not null unique,
  customer_id uuid not null references public.profiles(id),
  shop_id uuid not null references public.shops(id),
  shop_name text not null default '',
  shop_phone text not null default '',
  customer_name text not null default '',
  customer_phone text not null default '',
  delivery_address text not null check (length(trim(delivery_address)) > 0),
  delivery_note text not null default '',
  delivery_slot text not null default 'deliverNow' check (
    delivery_slot in ('deliverNow', 'eveningSlot', 'pickupAtShop')
  ),
  payment_method text not null default 'cod' check (payment_method in ('cod', 'khata')),
  voice_or_list_note text not null default '',
  slip_photo_path text,
  assigned_helper text not null default 'Owner (Self)',
  cash_collected boolean not null default false,
  status text not null default 'placed' check (
    status in (
      'placed', 'reviewing', 'missing_item_alert', 'packing',
      'out_for_delivery', 'delivered', 'closed', 'cancelled'
    )
  ),
  original_total numeric(10,2) not null default 0 check (original_total >= 0),
  adjusted_total numeric(10,2) not null default 0 check (adjusted_total >= 0),
  delivery_rating int check (delivery_rating is null or (delivery_rating between 1 and 5)),
  placed_at timestamptz not null default now(),
  delivered_at timestamptz,
  closed_at timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid not null references public.master_products(id) on delete restrict,
  product_name text not null,
  pack_size text not null default '',
  barcode text,
  unit_price numeric(10,2) not null check (unit_price >= 0),
  quantity int not null check (quantity > 0),
  is_loose_weight boolean not null default false,
  final_weight_kg numeric(10,3) check (final_weight_kg is null or final_weight_kg > 0),
  availability text not null default 'pending' check (
    availability in ('pending', 'available', 'missing')
  ),
  missing_stage text check (missing_stage is null or missing_stage in ('review', 'packing')),
  substitute_product_id uuid references public.master_products(id),
  substitute_name text,
  substitute_price numeric(10,2) check (substitute_price is null or substitute_price >= 0),
  customer_choice text not null default 'pending' check (
    customer_choice in ('pending', 'removed', 'accepted_substitute')
  )
);

create table if not exists public.order_status_logs (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  status text not null check (
    status in (
      'placed', 'reviewing', 'missing_item_alert', 'packing',
      'out_for_delivery', 'delivered', 'closed', 'cancelled'
    )
  ),
  note text not null default '',
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.order_issues (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  order_item_id uuid references public.order_items(id) on delete set null,
  customer_id uuid not null references public.profiles(id),
  item_name text not null default '',
  reason text not null check (reason in ('missing', 'damaged', 'wrongPack', 'other')),
  note text not null default '',
  resolved boolean not null default false,
  created_at timestamptz not null default now()
);

-- Enforce strict COD on all newly inserted orders (historical khata preserved).
create or replace function public.enforce_order_integrity()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if new.payment_method <> 'cod' then
      raise exception 'Only Cash on Delivery (cod) is permitted for new orders';
    end if;
    new.status := 'placed';
  elsif tg_op = 'UPDATE' then
    if old.status in ('cancelled', 'closed') and new.status <> old.status then
      raise exception 'Terminal orders (% ) cannot transition to %', old.status, new.status;
    end if;
    if new.payment_method <> old.payment_method then
      raise exception 'Order payment_method cannot be changed after placement';
    end if;
    if old.status = 'missing_item_alert' and new.status = 'out_for_delivery' then
      raise exception 'Missing-item orders require customer approval before dispatch';
    end if;
    if new.status = 'delivered' and old.status <> 'out_for_delivery' then
      raise exception 'Orders can only be marked delivered from out_for_delivery';
    end if;
    if new.status = 'closed' and old.status <> 'delivered' then
      raise exception 'Orders can only be closed after delivery';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_orders_integrity on public.orders;
create trigger trg_orders_integrity
  before insert or update on public.orders
  for each row execute function public.enforce_order_integrity();

-- Server-side COD total calculation including loose-weight adjustments.
create or replace function public.recalculate_order_total(p_order_id uuid)
returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_total numeric(10,2);
begin
  select coalesce(sum(
    case
      when availability = 'missing' and customer_choice = 'accepted_substitute'
        then coalesce(substitute_price, 0) * quantity
      when availability = 'missing'
        then 0
      when is_loose_weight and final_weight_kg is not null and final_weight_kg > 0
        then round(unit_price * final_weight_kg)
      else unit_price * quantity
    end
  ), 0)
  into v_total
  from public.order_items
  where order_id = p_order_id;

  update public.orders
  set adjusted_total = v_total,
      updated_at = now()
  where id = p_order_id;

  return v_total;
end;
$$;

-- -----------------------------------------------------------------------------
-- 7. NOTIFICATIONS & HISTORICAL READ-ONLY KHATA LEDGER
-- -----------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  body text not null default '',
  read boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.khata_entries (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  date_label text not null,
  description text not null,
  amount numeric(10,2) not null,
  created_at timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 8. INDEXES
-- -----------------------------------------------------------------------------
create index if not exists idx_addresses_customer on public.addresses (customer_id);
create index if not exists idx_shops_area on public.shops (lower(area_colony)) where approval_status = 'approved';
create index if not exists idx_shops_coords on public.shops (latitude, longitude) where latitude is not null and longitude is not null;
create index if not exists idx_onboarding_status on public.shop_onboarding_requests (status, created_at desc);
create index if not exists idx_inventory_shop_stocked on public.shop_inventory (shop_id, is_stocked);
create index if not exists idx_inventory_product on public.shop_inventory (product_id);
create index if not exists idx_cart_customer_shop on public.cart_items (customer_id, shop_id);
create index if not exists idx_orders_customer on public.orders (customer_id, placed_at desc);
create index if not exists idx_orders_shop_status on public.orders (shop_id, status, placed_at desc);
create index if not exists idx_orders_missing_alert on public.orders (shop_id) where status = 'missing_item_alert';
create index if not exists idx_order_items_order on public.order_items (order_id);
create index if not exists idx_status_logs_order on public.order_status_logs (order_id, created_at);
create index if not exists idx_notifications_user_unread on public.notifications (user_id, read, created_at desc);

-- -----------------------------------------------------------------------------
-- 9. ROW LEVEL SECURITY (LEAST PRIVILEGE)
-- -----------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.addresses enable row level security;
alter table public.shops enable row level security;
alter table public.shop_onboarding_requests enable row level security;
alter table public.shop_inventory enable row level security;
alter table public.cart_items enable row level security;
alter table public.saved_baskets enable row level security;
alter table public.saved_basket_items enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_logs enable row level security;
alter table public.order_issues enable row level security;
alter table public.notifications enable row level security;
alter table public.khata_entries enable row level security;

-- Profiles (users cannot self-promote to admin via RLS WITH CHECK).
create policy "profiles_select_self_or_admin"
  on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());

create policy "profiles_update_self_no_role_escalation"
  on public.profiles for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid() and role in ('customer', 'shopkeeper'));

create policy "profiles_insert_self"
  on public.profiles for insert to authenticated
  with check (id = auth.uid() and role in ('customer', 'shopkeeper'));

-- Addresses
create policy "addresses_manage_own"
  on public.addresses for all to authenticated
  using (customer_id = auth.uid())
  with check (customer_id = auth.uid());

-- Shops (public read only for approved shops; owner/admin read own/all).
create policy "shops_select_approved_owner_admin"
  on public.shops for select to authenticated
  using (approval_status = 'approved' or owner_id = auth.uid() or public.is_admin());

create policy "shops_owner_update_own"
  on public.shops for update to authenticated
  using (owner_id = auth.uid() or public.is_admin())
  with check (owner_id = auth.uid() or public.is_admin());

-- Onboarding requests
create policy "onboarding_select_owner_or_admin"
  on public.shop_onboarding_requests for select to authenticated
  using (owner_id = auth.uid() or public.is_admin());

create policy "onboarding_owner_insert_update"
  on public.shop_onboarding_requests for insert to authenticated
  with check (owner_id = auth.uid() and status = 'pending_approval');

create policy "onboarding_owner_resubmit"
  on public.shop_onboarding_requests for update to authenticated
  using (owner_id = auth.uid() and status <> 'approved')
  with check (owner_id = auth.uid() and status = 'pending_approval');

create policy "onboarding_admin_manage"
  on public.shop_onboarding_requests for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- Shop inventory (read-only for customers; owners manage own shop only).
create policy "inventory_read_approved_shops"
  on public.shop_inventory for select to authenticated
  using (
    shop_id in (
      select id from public.shops
      where approval_status = 'approved' or owner_id = auth.uid()
    )
    or public.is_admin()
  );

create policy "inventory_owner_manage"
  on public.shop_inventory for all to authenticated
  using (shop_id in (select id from public.shops where owner_id = auth.uid()))
  with check (shop_id in (select id from public.shops where owner_id = auth.uid()));

-- Carts & saved baskets
create policy "cart_manage_own"
  on public.cart_items for all to authenticated
  using (customer_id = auth.uid())
  with check (customer_id = auth.uid());

create policy "saved_baskets_manage_own"
  on public.saved_baskets for all to authenticated
  using (customer_id = auth.uid())
  with check (customer_id = auth.uid());

create policy "saved_basket_items_manage_own"
  on public.saved_basket_items for all to authenticated
  using (basket_id in (select id from public.saved_baskets where customer_id = auth.uid()))
  with check (basket_id in (select id from public.saved_baskets where customer_id = auth.uid()));

-- Orders (strict participant checks; no DELETE allowed).
create policy "orders_select_participants"
  on public.orders for select to authenticated
  using (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
    or public.is_admin()
  );

create policy "orders_insert_customer"
  on public.orders for insert to authenticated
  with check (customer_id = auth.uid() and payment_method = 'cod');

create policy "orders_update_participants"
  on public.orders for update to authenticated
  using (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
  )
  with check (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
  );

-- Order items (customers may only INSERT on own order; updates constrained to participants).
create policy "order_items_select_participants"
  on public.order_items for select to authenticated
  using (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
    or public.is_admin()
  );

create policy "order_items_insert_customer"
  on public.order_items for insert to authenticated
  with check (
    order_id in (select id from public.orders where customer_id = auth.uid())
  );

create policy "order_items_update_participants"
  on public.order_items for update to authenticated
  using (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );

-- Order status logs (append-only).
create policy "status_logs_select_participants"
  on public.order_status_logs for select to authenticated
  using (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
    or public.is_admin()
  );

create policy "status_logs_insert_participants"
  on public.order_status_logs for insert to authenticated
  with check (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );

-- Order issues
create policy "order_issues_select_participants"
  on public.order_issues for select to authenticated
  using (
    customer_id = auth.uid()
    or order_id in (
      select id from public.orders
      where shop_id in (select id from public.shops where owner_id = auth.uid())
    )
    or public.is_admin()
  );

create policy "order_issues_insert_customer"
  on public.order_issues for insert to authenticated
  with check (customer_id = auth.uid());

-- Notifications & Historical Khata (read-only for customers).
create policy "notifications_manage_own"
  on public.notifications for all to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy "khata_select_own_historical"
  on public.khata_entries for select to authenticated
  using (customer_id = auth.uid() or public.is_admin());

-- =============================================================================
-- NOTES ON `public.master_products` (READ-ONLY)
-- Keep existing RLS policies allowing `SELECT` on active rows (`is_active = true`).
-- Do NOT grant INSERT/UPDATE/DELETE to `anon` or `authenticated`.
-- =============================================================================
