-- MenuScan core schema.
--
-- Tenancy: organization -> restaurants -> everything else. Every tenant-owned
-- table carries restaurant_id so row-level security never needs a join, and
-- composite foreign keys stop rows from pointing across tenants.
--
-- Money is stored as integers in the currency's minor unit (cents, or whole
-- francs for zero-decimal currencies such as RWF).

create schema if not exists app_private;

create type public.member_role as enum ('staff', 'manager', 'owner');
create type public.order_status as enum
  ('pending', 'confirmed', 'preparing', 'ready', 'served', 'cancelled', 'refunded');
create type public.payment_status as enum ('pending', 'completed', 'refunded');
create type public.payment_method as enum ('cash', 'card', 'momo');
create type public.notification_type as enum
  ('order_update', 'promotion', 'loyalty_reward', 'general');

-- Platform ------------------------------------------------------------------

create table public.plans (
  code            text primary key,
  name            text not null,
  sort_order      int not null default 0,
  max_restaurants int not null check (max_restaurants > 0),
  max_dishes      int not null check (max_dishes > 0), -- per restaurant
  max_members     int not null check (max_members > 0),
  has_analytics   boolean not null default false,
  has_promotions  boolean not null default false
);

insert into public.plans values
  ('free',   'Free',   0,  1,   40,   3, false, false),
  ('growth', 'Growth', 1,  5,  300,  25, true,  true),
  ('scale',  'Scale',  2, 100, 2000, 500, true,  true);

create table public.profiles (
  id               uuid primary key references auth.users (id) on delete cascade,
  display_name     text not null default '' check (char_length(display_name) <= 80),
  preferences      jsonb not null default '{}'::jsonb,
  marketing_opt_in boolean not null default false,
  created_at       timestamptz not null default now()
);

create table public.organizations (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(btrim(name)) between 2 and 80),
  plan_code    text not null default 'free' references public.plans (code),
  is_suspended boolean not null default false,
  created_at   timestamptz not null default now()
);

create table public.memberships (
  organization_id uuid not null references public.organizations (id) on delete cascade,
  user_id         uuid not null references auth.users (id) on delete cascade,
  role            public.member_role not null,
  created_at      timestamptz not null default now(),
  primary key (organization_id, user_id)
);
create index memberships_user_idx on public.memberships (user_id);

create table public.invitations (
  id              uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations (id) on delete cascade,
  email           text not null check (email = lower(btrim(email)) and email like '%_@_%'),
  role            public.member_role not null check (role <> 'owner'),
  created_at      timestamptz not null default now(),
  unique (organization_id, email)
);
create index invitations_email_idx on public.invitations (email);

-- Restaurants and menus -----------------------------------------------------

create table public.restaurants (
  id                 uuid primary key default gen_random_uuid(),
  organization_id    uuid not null references public.organizations (id) on delete cascade,
  name               text not null check (char_length(btrim(name)) between 2 and 80),
  slug               text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) <= 60),
  description        text not null default '' check (char_length(description) <= 500),
  address            text not null default '' check (char_length(address) <= 200),
  phone              text not null default '' check (char_length(phone) <= 40),
  currency           text not null default 'USD' check (currency ~ '^[A-Z]{3}$'),
  timezone           text not null default 'UTC',
  brand_color        text not null default '#FE6D00' check (brand_color ~ '^#[0-9A-Fa-f]{6}$'),
  logo_url           text,
  tax_rate_bp        int not null default 0 check (tax_rate_bp between 0 and 5000),
  prices_include_tax boolean not null default true,
  -- Share of spend returned as points; one point is worth one minor unit.
  loyalty_earn_bp    int not null default 0 check (loyalty_earn_bp between 0 and 5000),
  accepts_orders     boolean not null default true,
  is_published       boolean not null default true,
  created_at         timestamptz not null default now()
);
create index restaurants_organization_idx on public.restaurants (organization_id);

create table public.dining_tables (
  id            uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  label         text not null check (char_length(btrim(label)) between 1 and 30),
  -- Unguessable; printed inside the QR code. Rotating it invalidates old codes.
  qr_token      uuid not null unique default gen_random_uuid(),
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  unique (restaurant_id, label)
);

create table public.categories (
  id            uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  name          text not null check (char_length(btrim(name)) between 1 and 60),
  translations  jsonb not null default '{}'::jsonb,
  sort_order    int not null default 0,
  is_active     boolean not null default true,
  unique (id, restaurant_id)
);
create index categories_restaurant_idx on public.categories (restaurant_id, sort_order);

create table public.dishes (
  id            uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  category_id   uuid not null,
  name          text not null check (char_length(btrim(name)) between 1 and 100),
  description   text not null default '' check (char_length(description) <= 1000),
  translations  jsonb not null default '{}'::jsonb,
  price_minor   bigint not null check (price_minor between 0 and 1000000000),
  image_url     text,
  video_url     text,
  dietary       text[] not null default '{}',
  allergens     text[] not null default '{}',
  calories      int check (calories between 0 and 20000),
  -- [{id, name, min, max, options: [{id, name, price_minor}]}]
  option_groups jsonb not null default '[]'::jsonb,
  is_available  boolean not null default true,
  is_popular    boolean not null default false,
  sort_order    int not null default 0,
  rating_sum    int not null default 0,
  rating_count  int not null default 0,
  created_at    timestamptz not null default now(),
  unique (id, restaurant_id),
  foreign key (category_id, restaurant_id)
    references public.categories (id, restaurant_id) on delete cascade
);
create index dishes_restaurant_idx on public.dishes (restaurant_id, sort_order);
create index dishes_category_idx on public.dishes (category_id, restaurant_id);

-- Orders --------------------------------------------------------------------

create table app_private.order_counters (
  restaurant_id uuid primary key references public.restaurants (id) on delete cascade,
  last_number   int not null
);

create table public.orders (
  id              uuid primary key default gen_random_uuid(),
  restaurant_id   uuid not null references public.restaurants (id) on delete cascade,
  user_id         uuid references auth.users (id) on delete set null,
  table_id        uuid references public.dining_tables (id) on delete set null,
  table_label     text not null,
  number          int not null,
  status          public.order_status not null default 'pending',
  payment_method  public.payment_method not null default 'cash',
  payment_status  public.payment_status not null default 'pending',
  currency        text not null,
  subtotal_minor  bigint not null check (subtotal_minor >= 0),
  discount_minor  bigint not null default 0 check (discount_minor between 0 and subtotal_minor),
  tax_minor       bigint not null check (tax_minor >= 0),
  tip_minor       bigint not null default 0 check (tip_minor >= 0),
  total_minor     bigint not null check (total_minor >= 0),
  note            text not null default '' check (char_length(note) <= 500),
  -- Supplied by the client so that retrying a request cannot order twice.
  client_ref      uuid not null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (restaurant_id, number),
  unique (user_id, client_ref),
  unique (id, restaurant_id)
);
create index orders_board_idx on public.orders (restaurant_id, created_at desc);
create index orders_user_idx on public.orders (user_id, created_at desc);
create index orders_table_idx on public.orders (table_id);

create table public.order_items (
  id               uuid primary key default gen_random_uuid(),
  order_id         uuid not null,
  restaurant_id    uuid not null,
  dish_id          uuid references public.dishes (id) on delete set null,
  -- Snapshots: later menu edits must not rewrite history.
  name             text not null,
  options          jsonb not null default '[]'::jsonb, -- [{name, price_minor}]
  unit_price_minor bigint not null check (unit_price_minor >= 0),
  quantity         int not null check (quantity between 1 and 50),
  note             text not null default '' check (char_length(note) <= 200),
  foreign key (order_id, restaurant_id)
    references public.orders (id, restaurant_id) on delete cascade
);
create index order_items_order_idx on public.order_items (order_id, restaurant_id);
create index order_items_dish_idx on public.order_items (dish_id);

-- Who moved or settled each order. Written only by trigger; lets managers
-- reconcile payments, refunds and points against the person who recorded them.
create table public.order_events (
  id             bigint generated always as identity primary key,
  order_id       uuid not null,
  restaurant_id  uuid not null,
  actor_id       uuid references auth.users (id) on delete set null,
  -- Who that was, kept after a team member deletes their account. Empty for
  -- diners, whose identity must not outlive their account.
  actor_label    text not null default '',
  status         public.order_status not null,
  payment_status public.payment_status not null,
  payment_method public.payment_method not null,
  created_at     timestamptz not null default now(),
  foreign key (order_id, restaurant_id)
    references public.orders (id, restaurant_id) on delete cascade
);
create index order_events_order_idx on public.order_events (order_id, restaurant_id);
create index order_events_restaurant_idx on public.order_events (restaurant_id, created_at desc);
create index order_events_actor_idx on public.order_events (actor_id);

create table public.loyalty_transactions (
  id            uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  user_id       uuid not null references auth.users (id) on delete cascade,
  order_id      uuid references public.orders (id) on delete set null,
  points        bigint not null check (points <> 0),
  reason        text not null check (reason in ('earned', 'redeemed', 'restored', 'reversed')),
  created_at    timestamptz not null default now(),
  unique (order_id, reason)
);
create index loyalty_user_idx on public.loyalty_transactions (user_id, restaurant_id);
create index loyalty_restaurant_idx on public.loyalty_transactions (restaurant_id);

create table public.reviews (
  id            uuid primary key default gen_random_uuid(),
  restaurant_id uuid not null references public.restaurants (id) on delete cascade,
  dish_id       uuid not null,
  order_id      uuid references public.orders (id) on delete set null,
  user_id       uuid references auth.users (id) on delete set null,
  author_name   text not null,
  rating        int not null check (rating between 1 and 5),
  comment       text not null default '' check (char_length(comment) <= 1000),
  reply         text check (char_length(reply) <= 1000),
  created_at    timestamptz not null default now(),
  unique (order_id, dish_id),
  foreign key (dish_id, restaurant_id)
    references public.dishes (id, restaurant_id) on delete cascade
);
create index reviews_dish_idx on public.reviews (dish_id, restaurant_id);
create index reviews_restaurant_idx on public.reviews (restaurant_id, created_at desc);
create index reviews_user_idx on public.reviews (user_id);

create table public.notifications (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references auth.users (id) on delete cascade,
  restaurant_id uuid references public.restaurants (id) on delete cascade,
  order_id      uuid references public.orders (id) on delete cascade,
  type          public.notification_type not null,
  title         text not null check (char_length(title) <= 100),
  message       text not null default '' check (char_length(message) <= 500),
  is_read       boolean not null default false,
  created_at    timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);
create index notifications_restaurant_idx on public.notifications (restaurant_id, created_at);
create index notifications_order_idx on public.notifications (order_id);
