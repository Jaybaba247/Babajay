-- RGM Marketplace release migration (2026-12-13)
-- Apply after the existing core marketplace schema.
alter table public.orders add column if not exists payment_reference text;
alter table public.orders add column if not exists paid_at timestamptz;
create unique index if not exists orders_payment_reference_unique on public.orders(payment_reference) where payment_reference is not null;

create table if not exists public.hotel_bookings (
 id uuid primary key default gen_random_uuid(),
 hotel_listing_id uuid not null references public.listings(id) on delete cascade,
 guest_id uuid not null references public.profiles(id) on delete cascade,
 seller_id uuid not null references public.profiles(id) on delete cascade,
 check_in date not null, check_out date not null,
 guest_count integer not null default 1 check(guest_count between 1 and 20),
 guest_name text not null, guest_phone text not null, guest_note text,
 status text not null default 'requested' check(status in ('requested','accepted','rejected','cancelled','completed')),
 payment_status text not null default 'pending' check(payment_status in ('pending','paid','failed','refunded')),
 total_amount numeric(14,2),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
 constraint hotel_booking_dates_check check(check_out>check_in)
);
create index if not exists hotel_bookings_guest_created_idx on public.hotel_bookings(guest_id,created_at desc);
create index if not exists hotel_bookings_seller_created_idx on public.hotel_bookings(seller_id,created_at desc);
alter table public.hotel_bookings enable row level security;
grant select,insert on public.hotel_bookings to authenticated;
grant update(status,updated_at) on public.hotel_bookings to authenticated;
drop policy if exists "Guests and hotels view their bookings" on public.hotel_bookings;
create policy "Guests and hotels view their bookings" on public.hotel_bookings for select to authenticated
 using(guest_id=auth.uid() or seller_id=auth.uid() or exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));
drop policy if exists "Guests request hotel bookings" on public.hotel_bookings;
create policy "Guests request hotel bookings" on public.hotel_bookings for insert to authenticated with check(
 guest_id=auth.uid() and guest_id<>seller_id and exists(select 1 from public.listings l where l.id=hotel_listing_id and l.seller_id=seller_id and l.status='active' and (l.category ilike 'hotel%' or l.category ilike '%stay%'))
);
drop policy if exists "Hotels update booking status" on public.hotel_bookings;
create policy "Hotels update booking status" on public.hotel_bookings for update to authenticated using(seller_id=auth.uid()) with check(seller_id=auth.uid());
drop policy if exists "Admins manage hotel bookings" on public.hotel_bookings;
create policy "Admins manage hotel bookings" on public.hotel_bookings for all to authenticated using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin')) with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

create or replace function public.rgm_prepare_hotel_booking()
returns trigger language plpgsql set search_path='' as $$
declare owner_id uuid; category_name text;
begin
 if tg_op='INSERT' then
  if auth.uid() is null or new.guest_id<>auth.uid() then raise exception 'You can only book for your own account'; end if;
  select seller_id,category into owner_id,category_name from public.listings where id=new.hotel_listing_id and status='active';
  if not found or owner_id=new.guest_id or not(coalesce(category_name,'') ilike 'hotel%' or coalesce(category_name,'') ilike '%stay%') then raise exception 'This listing is not an active hotel or stay'; end if;
  if new.check_out<=new.check_in or new.check_in<current_date or new.guest_count not between 1 and 20 then raise exception 'Enter valid booking dates and guest count'; end if;
  new.seller_id:=owner_id;new.status:='requested';new.payment_status:='pending';new.updated_at:=now();return new;
 end if;
 if auth.uid() is null or auth.uid()<>old.seller_id then raise exception 'Only the hotel can update this booking'; end if;
 if new.id is distinct from old.id or new.hotel_listing_id is distinct from old.hotel_listing_id or new.guest_id is distinct from old.guest_id or new.seller_id is distinct from old.seller_id or new.check_in is distinct from old.check_in or new.check_out is distinct from old.check_out or new.guest_count is distinct from old.guest_count or new.guest_name is distinct from old.guest_name or new.guest_phone is distinct from old.guest_phone or new.guest_note is distinct from old.guest_note or new.payment_status is distinct from old.payment_status or new.total_amount is distinct from old.total_amount or new.created_at is distinct from old.created_at then raise exception 'Booking details cannot be changed'; end if;
 if not((old.status='requested' and new.status in ('accepted','rejected','cancelled')) or (old.status='accepted' and new.status in ('completed','cancelled'))) then raise exception 'This booking status transition is not allowed'; end if;
 new.updated_at:=now();return new;
end $$;
drop trigger if exists rgm_prepare_hotel_booking on public.hotel_bookings;
create trigger rgm_prepare_hotel_booking before insert or update on public.hotel_bookings for each row execute function public.rgm_prepare_hotel_booking();

create or replace function public.rgm_guard_delivery_partner()
returns trigger language plpgsql set search_path='' as $$
declare actual_role text;
begin
 if tg_op='INSERT' then
  if auth.uid() is null or new.profile_id<>auth.uid() then raise exception 'Register delivery service under your own account'; end if;
  select role into actual_role from public.profiles where id=auth.uid();
  if actual_role<>'delivery' then raise exception 'A delivery partner account is required'; end if;
  new.verification_status:='pending';new.available:=coalesce(new.available,true);return new;
 end if;
 if new.profile_id is distinct from old.profile_id or new.id is distinct from old.id then raise exception 'Delivery profile identity cannot be changed'; end if;
 if auth.uid()=old.profile_id then
  if new.verification_status is distinct from old.verification_status then raise exception 'Only an administrator can verify delivery partners'; end if;
 elsif not exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin') then raise exception 'Not authorized to update this delivery partner'; end if;
 return new;
end $$;
drop trigger if exists rgm_guard_delivery_partner on public.delivery_partners;
create trigger rgm_guard_delivery_partner before insert or update on public.delivery_partners for each row execute function public.rgm_guard_delivery_partner();
drop policy if exists "Partners update own details" on public.delivery_partners;
create policy "Partners update own details" on public.delivery_partners for update to authenticated using(profile_id=auth.uid()) with check(profile_id=auth.uid());
drop policy if exists "Admins manage delivery partners" on public.delivery_partners;
create policy "Admins manage delivery partners" on public.delivery_partners for all to authenticated using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin')) with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));
drop policy if exists "Sellers view verified delivery partners" on public.delivery_partners;
create policy "Sellers view verified delivery partners" on public.delivery_partners for select to authenticated using(verification_status='verified' or profile_id=auth.uid() or exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));
revoke update on public.delivery_partners from authenticated;
grant update(coverage_state,coverage_city,available,verification_status) on public.delivery_partners to authenticated;

drop policy if exists "Admins manage all listings" on public.listings;
create policy "Admins manage all listings" on public.listings for all to authenticated
 using(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'))
 with check(exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

-- Only the server-side Paystack verifier may change payment status/reference.
create or replace function public.rgm_secure_order_write()
returns trigger language plpgsql set search_path='' as $$
declare listing_seller uuid; listing_price numeric;
begin
 if tg_op='INSERT' then
  if auth.uid() is null or new.buyer_id<>auth.uid() then raise exception 'You can only create an order for your own account'; end if;
  select seller_id,price into listing_seller,listing_price from public.listings where id=new.listing_id and status='active';
  if not found or listing_seller=new.buyer_id or listing_price is null or listing_price<0 then raise exception 'This listing cannot be ordered at a fixed price'; end if;
  if new.payment_method not in ('direct','online') then raise exception 'Invalid payment method'; end if;
  new.seller_id:=listing_seller;new.unit_price:=listing_price;new.total:=listing_price*new.quantity;new.total_price:=new.total;
  new.payment_status:='pending';new.order_status:='pending';new.status:='requested';new.updated_at:=now();return new;
 end if;
 if auth.role()='service_role' then
  if new.id is distinct from old.id or new.listing_id is distinct from old.listing_id or new.buyer_id is distinct from old.buyer_id or new.seller_id is distinct from old.seller_id or new.quantity is distinct from old.quantity or new.unit_price is distinct from old.unit_price or new.total is distinct from old.total or new.total_price is distinct from old.total_price or new.buyer_note is distinct from old.buyer_note or new.created_at is distinct from old.created_at or new.payment_method is distinct from old.payment_method or new.status is distinct from old.status or new.order_status is distinct from old.order_status or new.delivery_method is distinct from old.delivery_method or new.delivery_address is distinct from old.delivery_address then raise exception 'Service payment updates cannot change order details'; end if;
  return new;
 end if;
 if auth.uid() is null or auth.uid()<>old.seller_id then raise exception 'Only the seller can update this order'; end if;
 if new.id is distinct from old.id or new.listing_id is distinct from old.listing_id or new.buyer_id is distinct from old.buyer_id or new.seller_id is distinct from old.seller_id or new.quantity is distinct from old.quantity or new.unit_price is distinct from old.unit_price or new.total is distinct from old.total or new.total_price is distinct from old.total_price or new.buyer_note is distinct from old.buyer_note or new.created_at is distinct from old.created_at or new.payment_method is distinct from old.payment_method or new.payment_status is distinct from old.payment_status or new.payment_reference is distinct from old.payment_reference or new.paid_at is distinct from old.paid_at or new.delivery_method is distinct from old.delivery_method or new.delivery_address is distinct from old.delivery_address then raise exception 'Order pricing, payment and delivery details cannot be changed by the seller'; end if;
 if not((old.status='requested' and new.status in ('accepted','rejected','cancelled')) or (old.status='accepted' and new.status in ('fulfilled','cancelled'))) then raise exception 'This order status transition is not allowed'; end if;
 new.order_status:=case new.status when 'requested' then 'pending' when 'accepted' then 'accepted' when 'fulfilled' then 'completed' when 'rejected' then 'cancelled' when 'cancelled' then 'cancelled' end;
 new.updated_at:=now();return new;
end $$;
revoke update on public.orders from authenticated;
grant update(status) on public.orders to authenticated;
grant select,insert on public.orders to authenticated;

-- Allow the public registration flow to create delivery profiles, never admin profiles.
create or replace function public.rgm_handle_new_user()
returns trigger language plpgsql security definer set search_path='' as $$
declare requested_role text;
begin
 requested_role:=case
  when new.raw_user_meta_data->>'account_type'='seller' or new.raw_user_meta_data->>'role'='seller' then 'seller'
  when new.raw_user_meta_data->>'account_type'='delivery' or new.raw_user_meta_data->>'role'='delivery' then 'delivery'
  else 'buyer' end;
 insert into public.profiles(id,full_name,phone,role)
 values(new.id,coalesce(new.raw_user_meta_data->>'full_name',''),new.raw_user_meta_data->>'phone',requested_role)
 on conflict(id) do nothing;
 return new;
end $$;
