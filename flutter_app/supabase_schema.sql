-- Purchoony Supabase Schema (Cash on Delivery Kirana App)
create extension if not exists "pgcrypto";

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('customer', 'shopkeeper')) default 'customer',
  full_name text not null,
  email text unique,
  email_verified boolean not null default false,
  phone text not null unique,
  area_colony text not null,
  default_lat double precision,
  default_lng double precision,
  location_mode text not null default 'manual' check (location_mode in ('gps', 'manual')),
  created_at timestamptz not null default now()
);

create table if not exists public.addresses (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.profiles(id) on delete cascade,
  label text not null default 'Home',
  house_flat text not null,
  landmark text not null,
  area_colony text not null,
  latitude double precision,
  longitude double precision,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null,
  phone text not null,
  street_landmark text not null,
  area_colony text not null,
  latitude double precision,
  longitude double precision,
  walk_distance_label text default 'Nearby',
  open_time time not null default '07:00',
  close_time time not null default '22:00',
  min_order_amount numeric(10,2) not null default 0,
  categories text[] not null default '{}',
  is_open boolean not null default true,
  approval_status text not null default 'pending_approval' check (
    approval_status in ('pending_approval', 'approved', 'rejected')
  ),
  created_at timestamptz not null default now()
);

create table if not exists public.shop_onboarding_requests (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  owner_email text not null,
  shop_name text not null,
  owner_name text not null,
  phone text not null,
  street_landmark text not null,
  area_colony text not null,
  latitude double precision,
  longitude double precision,
  open_time text not null default '7:00 AM',
  close_time text not null default '10:00 PM',
  min_order_amount numeric(10,2) not null default 0,
  categories text[] not null default '{}',
  business_notes text default '',
  status text not null default 'pending_approval' check (
    status in ('pending_approval', 'approved', 'rejected')
  ),
  admin_notes text,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner_id)
);

create table if not exists public.master_products (
  id uuid primary key default gen_random_uuid(),
  barcode text unique,
  name text not null,
  brand text,
  category text not null,
  pack_size text not null,
  mrp numeric(10,2) not null,
  contents_description text,
  image_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.master_product_images (
  id uuid primary key default gen_random_uuid(),
  master_product_id uuid not null references public.master_products(id) on delete cascade,
  image_url text not null check (length(btrim(image_url)) > 0),
  display_order integer not null default 0 check (display_order >= 0),
  is_primary boolean not null default false,
  alt_text text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.shop_inventory (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  product_id uuid not null references public.master_products(id) on delete cascade,
  price numeric(10,2) not null,
  is_stocked boolean not null default false,
  updated_at timestamptz not null default now(),
  unique (shop_id, product_id)
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  order_code text not null unique,
  customer_id uuid not null references public.profiles(id),
  shop_id uuid not null references public.shops(id),
  delivery_address text not null,
  delivery_note text,
  payment_method text not null default 'COD' check (payment_method = 'COD'),
  status text not null default 'placed' check (
    status in (
      'placed',
      'reviewing',
      'missing_item_alert',
      'packing',
      'out_for_delivery',
      'delivered',
      'closed',
      'cancelled'
    )
  ),
  original_total numeric(10,2) not null default 0,
  adjusted_total numeric(10,2) not null default 0,
  delivery_rating int check (delivery_rating between 1 and 5),
  placed_at timestamptz not null default now(),
  delivered_at timestamptz,
  closed_at timestamptz,
  updated_at timestamptz not null default now()
);

create table if not exists public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  product_id uuid references public.master_products(id),
  product_name text not null,
  pack_size text not null,
  unit_price numeric(10,2) not null,
  quantity int not null check (quantity > 0),
  availability text not null default 'pending' check (
    availability in ('pending', 'available', 'missing')
  ),
  missing_stage text check (missing_stage in ('review', 'packing')),
  substitute_product_id uuid references public.master_products(id),
  substitute_name text,
  substitute_price numeric(10,2),
  customer_choice text not null default 'pending' check (
    customer_choice in ('pending', 'removed', 'accepted_substitute')
  )
);

create table if not exists public.order_status_logs (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  status text not null,
  note text,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.order_issues (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  order_item_id uuid references public.order_items(id) on delete set null,
  customer_id uuid not null references public.profiles(id),
  reason text not null check (reason in ('missing', 'damaged', 'wrong_pack', 'other')),
  note text,
  resolved boolean not null default false,
  created_at timestamptz not null default now()
);

-- Indexes
create index if not exists idx_shops_area on public.shops (lower(area_colony));
create index if not exists idx_shops_coords on public.shops (latitude, longitude) where latitude is not null and longitude is not null;
create unique index if not exists uq_master_product_images_one_primary on public.master_product_images (master_product_id) where is_primary = true;
create unique index if not exists uq_master_product_images_product_url on public.master_product_images (master_product_id, image_url);
create index if not exists idx_master_product_images_product_order on public.master_product_images (master_product_id, display_order asc, is_primary desc, created_at asc, id asc);
create index if not exists idx_master_product_images_primary_lookup on public.master_product_images (master_product_id, is_primary desc, display_order asc);
create index if not exists idx_inventory_shop_stocked on public.shop_inventory (shop_id, is_stocked);
create index if not exists idx_orders_customer on public.orders (customer_id, placed_at desc);
create index if not exists idx_orders_shop_status on public.orders (shop_id, status, placed_at desc);
create index if not exists idx_orders_missing_alert on public.orders (shop_id, status) where status = 'missing_item_alert';
create index if not exists idx_order_items_order on public.order_items (order_id);
create index if not exists idx_status_logs_order on public.order_status_logs (order_id, created_at);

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

-- Return registered shops sorted by Haversine distance from user's foreground location
create or replace function public.get_nearby_shops(
  user_lat double precision,
  user_lng double precision,
  max_km double precision default 3.0
)
returns table (
  id uuid,
  name text,
  phone text,
  street_landmark text,
  area_colony text,
  latitude double precision,
  longitude double precision,
  open_time time,
  close_time time,
  min_order_amount numeric,
  categories text[],
  is_open boolean,
  distance_km double precision
) as $$
  select
    s.id,
    s.name,
    s.phone,
    s.street_landmark,
    s.area_colony,
    s.latitude,
    s.longitude,
    s.open_time,
    s.close_time,
    s.min_order_amount,
    s.categories,
    s.is_open,
    round((
      6371 * acos(least(1.0, greatest(-1.0,
        cos(radians(user_lat)) * cos(radians(s.latitude)) *
        cos(radians(s.longitude) - radians(user_lng)) +
        sin(radians(user_lat)) * sin(radians(s.latitude))
      )))
    )::numeric, 2)::double precision as distance_km
  from public.shops s
  where s.approval_status = 'approved'
    and s.latitude is not null
    and s.longitude is not null
    and (
      6371 * acos(least(1.0, greatest(-1.0,
        cos(radians(user_lat)) * cos(radians(s.latitude)) *
        cos(radians(s.longitude) - radians(user_lng)) +
        sin(radians(user_lat)) * sin(radians(s.latitude))
      )))
    ) <= max_km
  order by distance_km asc;
$$ language sql stable security invoker;

-- Recalculate COD cash total server-side
create or replace function public.recalculate_order_total(p_order_id uuid)
returns numeric as $$
declare
  v_total numeric(10,2);
begin
  select coalesce(sum(
    case
      when availability in ('pending', 'available') then unit_price * quantity
      when availability = 'missing' and customer_choice = 'accepted_substitute'
        then coalesce(substitute_price, 0) * quantity
      else 0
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
$$ language plpgsql security definer;

-- Enable Row Level Security
alter table public.profiles enable row level security;
alter table public.addresses enable row level security;
alter table public.shops enable row level security;
alter table public.master_products enable row level security;
alter table public.master_product_images enable row level security;
alter table public.shop_inventory enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.order_status_logs enable row level security;
alter table public.order_issues enable row level security;

alter table public.shop_onboarding_requests enable row level security;

create policy "Users manage own profile"
  on public.profiles for all to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy "Customers manage own addresses"
  on public.addresses for all to authenticated
  using (customer_id = auth.uid()) with check (customer_id = auth.uid());

create policy "Authenticated users read approved or own shops"
  on public.shops for select to authenticated
  using (approval_status = 'approved' or owner_id = auth.uid());

create policy "Owners manage own shop"
  on public.shops for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy "Owners manage own onboarding requests"
  on public.shop_onboarding_requests for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy "Authenticated users read master catalog"
  on public.master_products for select to authenticated using (true);

create policy "Authenticated users read master product images"
  on public.master_product_images for select to authenticated using (true);

create policy "Authenticated users read shop stock"
  on public.shop_inventory for select to authenticated using (true);

create policy "Owners manage own stock"
  on public.shop_inventory for all to authenticated
  using (shop_id in (select id from public.shops where owner_id = auth.uid()))
  with check (shop_id in (select id from public.shops where owner_id = auth.uid()));

create policy "Participants view orders"
  on public.orders for select to authenticated
  using (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
  );

create policy "Customers insert orders"
  on public.orders for insert to authenticated
  with check (customer_id = auth.uid());

create policy "Participants update orders"
  on public.orders for update to authenticated
  using (
    customer_id = auth.uid()
    or shop_id in (select id from public.shops where owner_id = auth.uid())
  );

create policy "Participants view order items"
  on public.order_items for select to authenticated
  using (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );

create policy "Participants manage order items"
  on public.order_items for all to authenticated
  using (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );

create policy "Participants view status logs"
  on public.order_status_logs for select to authenticated
  using (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );

create policy "Participants insert status logs"
  on public.order_status_logs for insert to authenticated
  with check (
    order_id in (
      select id from public.orders
      where customer_id = auth.uid()
         or shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );

create policy "Customers manage own issues"
  on public.order_issues for all to authenticated
  using (
    customer_id = auth.uid()
    or order_id in (
      select id from public.orders
      where shop_id in (select id from public.shops where owner_id = auth.uid())
    )
  );
