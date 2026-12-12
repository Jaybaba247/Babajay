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
