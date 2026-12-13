-- RGM Marketplace database setup (Supabase SQL Editor)
-- Run this script in the Supabase SQL Editor. It is idempotent.
create extension if not exists pgcrypto;

create table if not exists public.listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  category text not null,
  price numeric(14,2),
  location text not null,
  description text not null,
  image_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.listings add column if not exists image_url text;
alter table public.listings add column if not exists updated_at timestamptz not null default now();
create index if not exists listings_created_at_idx on public.listings(created_at desc);
create index if not exists listings_seller_id_idx on public.listings(seller_id);
create index if not exists listings_category_idx on public.listings(category);
alter table public.listings enable row level security;
drop policy if exists "Listings are publicly readable" on public.listings;
create policy "Listings are publicly readable" on public.listings for select using (true);
drop policy if exists "Sellers can create own listings" on public.listings;
create policy "Sellers can create own listings" on public.listings for insert to authenticated with check (auth.uid() = seller_id);
drop policy if exists "Sellers can update own listings" on public.listings;
create policy "Sellers can update own listings" on public.listings for update to authenticated using (auth.uid() = seller_id) with check (auth.uid() = seller_id);
drop policy if exists "Sellers can delete own listings" on public.listings;
create policy "Sellers can delete own listings" on public.listings for delete to authenticated using (auth.uid() = seller_id);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid references public.listings(id) on delete set null,
  sender_id uuid not null references auth.users(id) on delete cascade,
  receiver_id uuid not null references auth.users(id) on delete cascade,
  content text not null check (char_length(content) between 1 and 5000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists messages_sender_created_idx on public.messages(sender_id,created_at desc);
create index if not exists messages_receiver_created_idx on public.messages(receiver_id,created_at desc);
alter table public.messages enable row level security;
drop policy if exists "Participants can read messages" on public.messages;
create policy "Participants can read messages" on public.messages for select to authenticated using (auth.uid() = sender_id or auth.uid() = receiver_id);
drop policy if exists "Senders can send messages" on public.messages;
create policy "Senders can send messages" on public.messages for insert to authenticated with check (auth.uid() = sender_id and sender_id <> receiver_id);
drop policy if exists "Receivers can mark messages read" on public.messages;
create policy "Receivers can mark messages read" on public.messages for update to authenticated using (auth.uid() = receiver_id) with check (auth.uid() = receiver_id);
-- Limit message updates to the read receipt only; receivers cannot edit message content.
revoke update on public.messages from authenticated;
grant update (read_at) on public.messages to authenticated;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('listing-images','listing-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Public can view listing images" on storage.objects;
create policy "Public can view listing images" on storage.objects for select using (bucket_id='listing-images');
drop policy if exists "Users upload own listing images" on storage.objects;
create policy "Users upload own listing images" on storage.objects for insert to authenticated with check (bucket_id='listing-images' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Users update own listing images" on storage.objects;
create policy "Users update own listing images" on storage.objects for update to authenticated using (bucket_id='listing-images' and (storage.foldername(name))[1]=auth.uid()::text) with check (bucket_id='listing-images' and (storage.foldername(name))[1]=auth.uid()::text);
drop policy if exists "Users delete own listing images" on storage.objects;
create policy "Users delete own listing images" on storage.objects for delete to authenticated using (bucket_id='listing-images' and (storage.foldername(name))[1]=auth.uid()::text);

-- Buyer/seller account profiles. Account type is chosen at registration and is not
-- editable by ordinary users; this prevents buyers granting themselves seller access.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  account_type text not null default 'buyer' check (account_type in ('buyer','seller')),
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
drop policy if exists "Users can read own profile" on public.profiles;
create policy "Users can read own profile" on public.profiles
  for select to authenticated using (auth.uid() = id);
grant select on public.profiles to authenticated;

create or replace function public.handle_new_user_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, phone, account_type)
  values (
    new.id,
    new.raw_user_meta_data ->> 'full_name',
    new.raw_user_meta_data ->> 'phone',
    case when new.raw_user_meta_data ->> 'account_type' = 'seller' then 'seller' else 'buyer' end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
  after insert on auth.users
  for each row execute procedure public.handle_new_user_profile();

-- Backfill accounts created before this migration. Existing accounts retain
-- seller access for compatibility with the previous marketplace behaviour.
insert into public.profiles (id, full_name, phone, account_type)
select
  u.id,
  u.raw_user_meta_data ->> 'full_name',
  u.raw_user_meta_data ->> 'phone',
  case when u.raw_user_meta_data ->> 'account_type' = 'buyer' then 'buyer' else 'seller' end
from auth.users u
on conflict (id) do nothing;

-- Enforce seller-only listing writes in the database, not just in the browser.
drop policy if exists "Sellers can create own listings" on public.listings;
create policy "Sellers can create own listings" on public.listings
  for insert to authenticated
  with check (
    auth.uid() = seller_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.account_type = 'seller')
  );
drop policy if exists "Sellers can update own listings" on public.listings;
create policy "Sellers can update own listings" on public.listings
  for update to authenticated
  using (
    auth.uid() = seller_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.account_type = 'seller')
  )
  with check (
    auth.uid() = seller_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.account_type = 'seller')
  );
drop policy if exists "Sellers can delete own listings" on public.listings;
create policy "Sellers can delete own listings" on public.listings
  for delete to authenticated
  using (
    auth.uid() = seller_id
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.account_type = 'seller')
  );

-- Buyer order requests. This workflow does not collect or confirm payment.
create table if not exists public.orders (
 id uuid primary key default gen_random_uuid(),
 listing_id uuid references public.listings(id) on delete set null,
 buyer_id uuid not null references auth.users(id) on delete cascade,
 seller_id uuid not null references auth.users(id) on delete cascade,
 quantity integer not null check (quantity between 1 and 1000),
 unit_price numeric(14,2) not null default 0 check (unit_price >= 0),
 total_price numeric(14,2) not null default 0 check (total_price >= 0),
 buyer_note text check (buyer_note is null or char_length(buyer_note) <= 2000),
 status text not null default 'requested' check (status in ('requested','accepted','rejected','fulfilled','cancelled')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 constraint orders_distinct_parties check (buyer_id <> seller_id)
);
create index if not exists orders_buyer_created_idx on public.orders(buyer_id,created_at desc);
create index if not exists orders_seller_created_idx on public.orders(seller_id,created_at desc);
alter table public.orders enable row level security;
drop policy if exists "Order participants can view orders" on public.orders;
create policy "Order participants can view orders" on public.orders for select to authenticated using (auth.uid()=buyer_id or auth.uid()=seller_id);
drop policy if exists "Buyers can create own order requests" on public.orders;
create policy "Buyers can create own order requests" on public.orders for insert to authenticated with check (
 auth.uid()=buyer_id and buyer_id<>seller_id and status='requested'
 and exists(select 1 from public.listings l where l.id=listing_id and l.seller_id=seller_id)
);
drop policy if exists "Sellers can update order status" on public.orders;
create policy "Sellers can update order status" on public.orders for update to authenticated using (auth.uid()=seller_id) with check (auth.uid()=seller_id);
revoke update on public.orders from authenticated;
grant select,insert on public.orders to authenticated;
grant update(status,updated_at) on public.orders to authenticated;


-- Secure order pricing and seller-controlled order state transitions.
-- The database derives seller and price from the selected listing; values sent
-- by a buyer's browser are never trusted for these fields.
create or replace function public.set_order_values_from_listing()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  listing_row record;
begin
  if auth.uid() is null or new.buyer_id <> auth.uid() then
    raise exception 'You can only create an order for your own account';
  end if;

  select l.seller_id, l.price
    into listing_row
    from public.listings l
   where l.id = new.listing_id;

  if not found then
    raise exception 'This listing is no longer available';
  end if;
  if listing_row.price is null then
    raise exception 'The seller must set a price before an order can be requested';
  end if;
  if listing_row.seller_id = new.buyer_id then
    raise exception 'You cannot order your own listing';
  end if;

  new.seller_id := listing_row.seller_id;
  new.unit_price := listing_row.price;
  new.total_price := listing_row.price * new.quantity;
  new.status := 'requested';
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists orders_set_values_before_insert on public.orders;
create trigger orders_set_values_before_insert
  before insert on public.orders
  for each row execute function public.set_order_values_from_listing();

create or replace function public.guard_order_status_transition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or auth.uid() <> old.seller_id then
    raise exception 'Only the seller can update this order';
  end if;

  if new.id is distinct from old.id
     or new.listing_id is distinct from old.listing_id
     or new.buyer_id is distinct from old.buyer_id
     or new.seller_id is distinct from old.seller_id
     or new.quantity is distinct from old.quantity
     or new.unit_price is distinct from old.unit_price
     or new.total_price is distinct from old.total_price
     or new.buyer_note is distinct from old.buyer_note
     or new.created_at is distinct from old.created_at then
    raise exception 'Order details cannot be changed after submission';
  end if;

  if not (
    (old.status = 'requested' and new.status in ('accepted','rejected','cancelled'))
    or (old.status = 'accepted' and new.status in ('fulfilled','cancelled'))
  ) then
    raise exception 'This order status transition is not allowed';
  end if;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists orders_guard_status_before_update on public.orders;
create trigger orders_guard_status_before_update
  before update on public.orders
  for each row execute function public.guard_order_status_transition();


-- Additional validation hardening (safe to re-run).
do $$
begin
  if not exists (
    select 1 from pg_constraint
     where conrelid = 'public.listings'::regclass
       and conname = 'listings_nonnegative_price_check'
  ) then
    alter table public.listings
      add constraint listings_nonnegative_price_check
      check (price is null or price >= 0) not valid;
  end if;
end;
$$;

-- A listing-linked message must be addressed to that listing's actual seller.
-- Generic replies without a listing_id remain available to existing conversations.
create or replace function public.validate_marketplace_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  actual_seller uuid;
begin
  if auth.uid() is null or new.sender_id <> auth.uid() then
    raise exception 'Messages must be sent from your signed-in account';
  end if;
  if new.sender_id = new.receiver_id then
    raise exception 'You cannot message yourself';
  end if;
  if char_length(btrim(new.content)) < 1 or char_length(new.content) > 5000 then
    raise exception 'Message must contain between 1 and 5000 characters';
  end if;

  if new.listing_id is not null then
    select l.seller_id into actual_seller
      from public.listings l
     where l.id = new.listing_id;
    if not found then
      raise exception 'The listing for this message no longer exists';
    end if;
    if actual_seller <> new.receiver_id then
      raise exception 'Listing enquiries must be sent to the listing seller';
    end if;
    if actual_seller = new.sender_id then
      raise exception 'Sellers cannot start an enquiry to themselves';
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists messages_validate_before_insert on public.messages;
create trigger messages_validate_before_insert
  before insert on public.messages
  for each row execute function public.validate_marketplace_message();
