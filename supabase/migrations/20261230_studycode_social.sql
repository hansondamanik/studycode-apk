-- =====================================================================
-- StudyCode AI — Social & Study Together Migration
-- Tables: profiles, friendships, chat_rooms, chat_members, messages
-- Includes: RLS policies, helper RPCs, profile trigger, and Realtime
-- =====================================================================

create extension if not exists pgcrypto;

-- 1. PROFILES
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,32}$'),
  display_name text not null default '',
  avatar_color text not null default '#6366f1',
  bio text not null default '',
  status text not null default 'online' check (status in ('online', 'focus', 'offline')),
  updated_at timestamptz not null default now()
);

-- 2. FRIENDSHIPS
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected')),
  created_at timestamptz not null default now(),
  constraint friendships_no_self check (requester_id <> addressee_id)
);

create unique index if not exists friendships_unique_pair_idx
  on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));

-- 3. CHAT ROOMS
create table if not exists public.chat_rooms (
  id uuid primary key default gen_random_uuid(),
  name text not null default '',
  is_group boolean not null default false,
  invite_code text unique,
  created_by uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- 4. CHAT MEMBERS
create table if not exists public.chat_members (
  room_id uuid not null references public.chat_rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

-- 5. MESSAGES
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.chat_rooms (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  content text not null check (char_length(content) > 0 and char_length(content) <= 8000),
  message_type text not null default 'text' check (message_type in ('text', 'code', 'progress')),
  created_at timestamptz not null default now()
);

create index if not exists messages_room_created_idx
  on public.messages (room_id, created_at asc);

-- Helper: check membership without triggering RLS recursion
create or replace function public.is_room_member(p_room_id uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1 from public.chat_members
    where room_id = p_room_id
      and user_id = (select auth.uid())
  );
$$;

-- Helper: auto-create profile on signup
create or replace function public.handle_new_studycode_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_base text;
  v_username text;
begin
  v_base := lower(regexp_replace(split_part(coalesce(new.email, 'user'), '@', 1), '[^a-z0-9_]', '_', 'g'));
  if char_length(v_base) < 3 then
    v_base := 'user_' || v_base;
  end if;
  v_base := left(v_base, 22);
  v_username := v_base || '_' || left(replace(new.id::text, '-', ''), 6);

  insert into public.profiles (id, username, display_name, avatar_color, status)
  values (
    new.id,
    v_username,
    coalesce(nullif(split_part(new.email, '@', 1), ''), 'Pelajar'),
    '#6366f1',
    'online'
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_studycode_profile on auth.users;
create trigger on_auth_user_created_studycode_profile
  after insert on auth.users
  for each row execute function public.handle_new_studycode_user();

-- Backfill profiles for existing auth.users who don't have a row yet
insert into public.profiles (id, username, display_name, avatar_color, status)
select
  u.id,
  left(lower(regexp_replace(split_part(coalesce(u.email, 'user'), '@', 1), '[^a-z0-9_]', '_', 'g')), 22)
    || '_' || left(replace(u.id::text, '-', ''), 6),
  coalesce(nullif(split_part(u.email, '@', 1), ''), 'Pelajar'),
  '#6366f1',
  'online'
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict do nothing;

-- =====================================================================
-- ROW LEVEL SECURITY (RLS)
-- =====================================================================
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.chat_rooms enable row level security;
alter table public.chat_members enable row level security;
alter table public.messages enable row level security;

revoke all on public.profiles, public.friendships, public.chat_rooms, public.chat_members, public.messages from anon;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.friendships to authenticated;
grant select, insert, update, delete on public.chat_rooms to authenticated;
grant select, insert, delete on public.chat_members to authenticated;
grant select, insert, delete on public.messages to authenticated;

-- PROFILES policies
drop policy if exists "Authenticated users can search profiles" on public.profiles;
create policy "Authenticated users can search profiles"
  on public.profiles for select to authenticated
  using (true);

drop policy if exists "Users can insert own profile" on public.profiles;
create policy "Users can insert own profile"
  on public.profiles for insert to authenticated
  with check ((select auth.uid()) = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
  on public.profiles for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- FRIENDSHIPS policies
drop policy if exists "Users can view their friendships" on public.friendships;
create policy "Users can view their friendships"
  on public.friendships for select to authenticated
  using ((select auth.uid()) in (requester_id, addressee_id));

drop policy if exists "Users can send friend requests" on public.friendships;
create policy "Users can send friend requests"
  on public.friendships for insert to authenticated
  with check ((select auth.uid()) = requester_id and status = 'pending');

drop policy if exists "Addressee can respond to friend requests" on public.friendships;
create policy "Addressee can respond to friend requests"
  on public.friendships for update to authenticated
  using ((select auth.uid()) = addressee_id)
  with check ((select auth.uid()) = addressee_id and status in ('accepted', 'rejected'));

drop policy if exists "Participants can remove friendships" on public.friendships;
create policy "Participants can remove friendships"
  on public.friendships for delete to authenticated
  using ((select auth.uid()) in (requester_id, addressee_id));

-- CHAT_ROOMS policies
drop policy if exists "Members can view their chat rooms" on public.chat_rooms;
create policy "Members can view their chat rooms"
  on public.chat_rooms for select to authenticated
  using (public.is_room_member(id) or created_by = (select auth.uid()));

drop policy if exists "Users can create chat rooms" on public.chat_rooms;
create policy "Users can create chat rooms"
  on public.chat_rooms for insert to authenticated
  with check ((select auth.uid()) = created_by);

drop policy if exists "Creators can update group rooms" on public.chat_rooms;
create policy "Creators can update group rooms"
  on public.chat_rooms for update to authenticated
  using ((select auth.uid()) = created_by)
  with check ((select auth.uid()) = created_by);

drop policy if exists "Creators can delete rooms" on public.chat_rooms;
create policy "Creators can delete rooms"
  on public.chat_rooms for delete to authenticated
  using ((select auth.uid()) = created_by);

-- CHAT_MEMBERS policies
drop policy if exists "Members can view room participants" on public.chat_members;
create policy "Members can view room participants"
  on public.chat_members for select to authenticated
  using (public.is_room_member(room_id));

drop policy if exists "Users can add themselves when creating room" on public.chat_members;
create policy "Users can add themselves when creating room"
  on public.chat_members for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.chat_rooms r
      where r.id = room_id and r.created_by = (select auth.uid())
    )
  );

drop policy if exists "Members can leave rooms" on public.chat_members;
create policy "Members can leave rooms"
  on public.chat_members for delete to authenticated
  using ((select auth.uid()) = user_id);

-- MESSAGES policies
drop policy if exists "Members can read room messages" on public.messages;
create policy "Members can read room messages"
  on public.messages for select to authenticated
  using (public.is_room_member(room_id));

drop policy if exists "Members can send messages" on public.messages;
create policy "Members can send messages"
  on public.messages for insert to authenticated
  with check (
    (select auth.uid()) = sender_id
    and public.is_room_member(room_id)
  );

drop policy if exists "Senders can delete own messages" on public.messages;
create policy "Senders can delete own messages"
  on public.messages for delete to authenticated
  using ((select auth.uid()) = sender_id);

-- =====================================================================
-- ATOMIC RPC HELPERS
-- =====================================================================

create or replace function public.get_or_create_direct_room(target_user_id uuid)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_room public.chat_rooms;
begin
  if v_me is null then
    raise exception 'Belum login.';
  end if;
  if target_user_id is null or target_user_id = v_me then
    raise exception 'Target teman tidak valid.';
  end if;

  if not exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and least(f.requester_id, f.addressee_id) = least(v_me, target_user_id)
      and greatest(f.requester_id, f.addressee_id) = greatest(v_me, target_user_id)
  ) then
    raise exception 'Kalian belum berteman.';
  end if;

  select r.* into v_room
  from public.chat_rooms r
  where r.is_group = false
    and exists (select 1 from public.chat_members m where m.room_id = r.id and m.user_id = v_me)
    and exists (select 1 from public.chat_members m where m.room_id = r.id and m.user_id = target_user_id)
  limit 1;

  if v_room.id is not null then
    return v_room;
  end if;

  insert into public.chat_rooms (name, is_group, created_by)
  values ('', false, v_me)
  returning * into v_room;

  insert into public.chat_members (room_id, user_id)
  values (v_room.id, v_me), (v_room.id, target_user_id)
  on conflict do nothing;

  return v_room;
end;
$$;

create or replace function public.create_group_room(p_name text)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_clean_name text := trim(coalesce(p_name, ''));
  v_code text;
  v_room public.chat_rooms;
begin
  if v_me is null then
    raise exception 'Belum login.';
  end if;
  if char_length(v_clean_name) < 2 then
    raise exception 'Nama grup minimal 2 karakter.';
  end if;

  v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  insert into public.chat_rooms (name, is_group, invite_code, created_by)
  values (left(v_clean_name, 80), true, v_code, v_me)
  returning * into v_room;

  insert into public.chat_members (room_id, user_id)
  values (v_room.id, v_me)
  on conflict do nothing;

  return v_room;
end;
$$;

create or replace function public.join_group_by_code(p_invite_code text)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_code text := upper(trim(coalesce(p_invite_code, '')));
  v_room public.chat_rooms;
begin
  if v_me is null then
    raise exception 'Belum login.';
  end if;
  if v_code = '' then
    raise exception 'Masukkan kode undangan.';
  end if;

  select * into v_room
  from public.chat_rooms
  where is_group = true
    and upper(invite_code) = v_code
  limit 1;

  if v_room.id is null then
    raise exception 'Grup dengan kode "%" tidak ditemukan.', v_code;
  end if;

  insert into public.chat_members (room_id, user_id)
  values (v_room.id, v_me)
  on conflict do nothing;

  return v_room;
end;
$$;

grant execute on function public.is_room_member(uuid) to authenticated;
grant execute on function public.get_or_create_direct_room(uuid) to authenticated;
grant execute on function public.create_group_room(text) to authenticated;
grant execute on function public.join_group_by_code(text) to authenticated;

-- =====================================================================
-- SUPABASE REALTIME
-- =====================================================================
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'messages'
  ) then
    alter publication supabase_realtime add table public.messages;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'friendships'
  ) then
    alter publication supabase_realtime add table public.friendships;
  end if;
end;
$$;
