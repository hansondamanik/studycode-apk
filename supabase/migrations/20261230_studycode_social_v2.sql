-- =====================================================================
-- StudyCode AI — Social & Chat v2 Migration
-- Adds: avatar_url & last_seen on profiles, attachments/read/reply on messages,
--       notifications table + auto-triggers, helper RPCs, Realtime, and
--       Supabase Storage buckets (avatars, chat-attachments) + RLS policies.
-- Safe to run multiple times (idempotent) after 20261230_studycode_social.sql.
-- =====================================================================

-- 1. PROFILES: avatar_url & last_seen
alter table public.profiles
  add column if not exists avatar_url text,
  add column if not exists last_seen timestamptz not null default now();

-- 2. MESSAGES: attachments, is_read, reply_to_id
alter table public.messages
  add column if not exists attachment_url text,
  add column if not exists attachment_name text,
  add column if not exists attachment_type text,
  add column if not exists is_read boolean not null default false,
  add column if not exists reply_to_id uuid references public.messages (id) on delete set null;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'messages_attachment_type_check'
  ) then
    alter table public.messages
      add constraint messages_attachment_type_check
      check (attachment_type is null or attachment_type in ('image', 'file', 'code'));
  end if;
end;
$$;

-- Relax content length check so attachment-only messages are allowed
alter table public.messages drop constraint if exists messages_content_check;
alter table public.messages
  add constraint messages_content_check
  check (
    (char_length(coalesce(content, '')) > 0 or attachment_url is not null)
    and char_length(coalesce(content, '')) <= 8000
  );

create index if not exists messages_room_unread_idx
  on public.messages (room_id, is_read, sender_id);

-- 3. NOTIFICATIONS TABLE
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  type text not null check (type in ('friend_request', 'friend_accepted', 'message', 'group_invite')),
  title text not null,
  body text not null default '',
  is_read boolean not null default false,
  related_id uuid,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_created_idx
  on public.notifications (user_id, is_read, created_at desc);

alter table public.notifications enable row level security;
revoke all on public.notifications from anon;
grant select, update, delete on public.notifications to authenticated;

drop policy if exists "Users can view own notifications" on public.notifications;
create policy "Users can view own notifications"
  on public.notifications for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can update own notifications" on public.notifications;
create policy "Users can update own notifications"
  on public.notifications for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own notifications" on public.notifications;
create policy "Users can delete own notifications"
  on public.notifications for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 4. AUTOMATIC NOTIFICATION TRIGGERS
create or replace function public.notify_on_friendship_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_actor_name text;
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    select coalesce(nullif(display_name, ''), username, 'Pengguna')
      into v_actor_name from public.profiles where id = new.requester_id;
    insert into public.notifications (user_id, type, title, body, related_id)
    values (
      new.addressee_id,
      'friend_request',
      'Permintaan Teman Baru',
      coalesce(v_actor_name, 'Seseorang') || ' ingin berteman denganmu.',
      new.id
    );
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'accepted' then
    select coalesce(nullif(display_name, ''), username, 'Teman')
      into v_actor_name from public.profiles where id = new.addressee_id;
    insert into public.notifications (user_id, type, title, body, related_id)
    values (
      new.requester_id,
      'friend_accepted',
      'Permintaan Teman Diterima',
      coalesce(v_actor_name, 'Temanmu') || ' menerima permintaan pertemananmu.',
      new.addressee_id
    );
  end if;
  return new;
end;
$$;

drop trigger if exists on_friendship_notify on public.friendships;
create trigger on_friendship_notify
  after insert or update on public.friendships
  for each row execute function public.notify_on_friendship_change();

create or replace function public.notify_on_new_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender_name text;
  v_room_name text;
  v_is_group boolean;
  v_preview text;
begin
  select coalesce(nullif(display_name, ''), username, 'Teman')
    into v_sender_name from public.profiles where id = new.sender_id;
  select name, is_group into v_room_name, v_is_group
    from public.chat_rooms where id = new.room_id;

  if new.attachment_type = 'image' then
    v_preview := 'Mengirim gambar' || case when coalesce(new.content, '') <> '' then ': ' || left(new.content, 80) else '' end;
  elsif new.attachment_type in ('file', 'code') and coalesce(new.attachment_name, '') <> '' then
    v_preview := 'Mengirim file: ' || left(new.attachment_name, 80);
  elsif new.message_type = 'code' then
    v_preview := 'Mengirim potongan kode';
  elsif new.message_type = 'progress' then
    v_preview := 'Membagikan progres belajar';
  else
    v_preview := left(coalesce(new.content, ''), 110);
  end if;

  insert into public.notifications (user_id, type, title, body, related_id)
  select
    m.user_id,
    'message',
    case when v_is_group then coalesce(nullif(v_room_name, ''), 'Grup Belajar') || ' • ' || v_sender_name else v_sender_name end,
    v_preview,
    new.room_id
  from public.chat_members m
  where m.room_id = new.room_id
    and m.user_id <> new.sender_id;

  return new;
end;
$$;

drop trigger if exists on_message_notify on public.messages;
create trigger on_message_notify
  after insert on public.messages
  for each row execute function public.notify_on_new_message();

create or replace function public.notify_on_group_join()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_room_name text;
  v_is_group boolean;
  v_creator uuid;
  v_joiner text;
begin
  select name, is_group, created_by into v_room_name, v_is_group, v_creator
    from public.chat_rooms where id = new.room_id;
  if coalesce(v_is_group, false) and v_creator is not null and v_creator <> new.user_id then
    select coalesce(nullif(display_name, ''), username, 'Pelajar')
      into v_joiner from public.profiles where id = new.user_id;
    insert into public.notifications (user_id, type, title, body, related_id)
    values (
      v_creator,
      'group_invite',
      'Anggota Baru Bergabung',
      v_joiner || ' bergabung ke grup ' || coalesce(nullif(v_room_name, ''), 'Belajar') || '.',
      new.room_id
    );
  end if;
  return new;
end;
$$;

drop trigger if exists on_group_member_notify on public.chat_members;
create trigger on_group_member_notify
  after insert on public.chat_members
  for each row execute function public.notify_on_group_join();

-- 5. SECURE HELPER RPCS (unread counts, mark read, mark all notifications)
create or replace function public.mark_room_messages_read(p_room_id uuid)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_count integer := 0;
begin
  if v_me is null then raise exception 'Belum login.'; end if;
  if not public.is_room_member(p_room_id) then raise exception 'Bukan anggota ruang.'; end if;

  update public.messages
    set is_read = true
  where room_id = p_room_id
    and sender_id <> v_me
    and is_read = false;
  get diagnostics v_count = row_count;

  update public.notifications
    set is_read = true
  where user_id = v_me
    and type = 'message'
    and related_id = p_room_id
    and is_read = false;

  return v_count;
end;
$$;

create or replace function public.get_unread_counts_by_room()
returns table (room_id uuid, unread_count bigint)
language sql
security definer
stable
set search_path = public
as $$
  select m.room_id, count(*)::bigint as unread_count
  from public.messages m
  join public.chat_members cm on cm.room_id = m.room_id and cm.user_id = (select auth.uid())
  where m.sender_id <> (select auth.uid())
    and m.is_read = false
  group by m.room_id;
$$;

create or replace function public.mark_all_notifications_read()
returns void
language sql
security definer
set search_path = public
as $$
  update public.notifications
    set is_read = true
  where user_id = (select auth.uid())
    and is_read = false;
$$;

grant execute on function public.mark_room_messages_read(uuid) to authenticated;
grant execute on function public.get_unread_counts_by_room() to authenticated;
grant execute on function public.mark_all_notifications_read() to authenticated;

-- 6. SUPABASE REALTIME
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications'
  ) then
    alter publication supabase_realtime add table public.notifications;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'profiles'
  ) then
    alter publication supabase_realtime add table public.profiles;
  end if;
end;
$$;

-- 7. SUPABASE STORAGE BUCKETS & RLS POLICIES
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  2097152,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

insert into storage.buckets (id, name, public, file_size_limit)
values (
  'chat-attachments',
  'chat-attachments',
  true,
  10485760
)
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit;

-- Avatars storage policies (upload/update/delete only inside own uid folder)
drop policy if exists "Public can view avatars" on storage.objects;
create policy "Public can view avatars"
  on storage.objects for select
  using (bucket_id = 'avatars');

drop policy if exists "Users can upload own avatar" on storage.objects;
create policy "Users can upload own avatar"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can update own avatar" on storage.objects;
create policy "Users can update own avatar"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can delete own avatar" on storage.objects;
create policy "Users can delete own avatar"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- Chat attachments storage policies (authenticated users can upload & read)
drop policy if exists "Public can view chat attachments" on storage.objects;
create policy "Public can view chat attachments"
  on storage.objects for select
  using (bucket_id = 'chat-attachments');

drop policy if exists "Authenticated users can upload chat attachments" on storage.objects;
create policy "Authenticated users can upload chat attachments"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'chat-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can delete own chat attachments" on storage.objects;
create policy "Users can delete own chat attachments"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'chat-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
