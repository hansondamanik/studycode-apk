-- =====================================================================
-- StudyCode AI — Social & Chat v3 Migration
-- Fixes: invite_code RLS policies on chat_rooms & chat_members + RPC
-- Adds:  poll_votes, message_reactions, poll_data, voice notes, pin msg
--        Realtime for poll_votes & message_reactions
-- Safe to run multiple times (idempotent) after v1 & v2 migrations.
-- =====================================================================

-- 1. FIX INVITE CODE RLS POLICIES & ATOMIC JOIN RPC
drop policy if exists "Authenticated users can find group rooms by invite code" on public.chat_rooms;
create policy "Authenticated users can find group rooms by invite code"
  on public.chat_rooms for select to authenticated
  using (is_group = true and invite_code is not null);

drop policy if exists "Users can join group rooms with invite code" on public.chat_members;
create policy "Users can join group rooms with invite code"
  on public.chat_members for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.chat_rooms r
      where r.id = room_id
        and r.is_group = true
        and r.invite_code is not null
    )
  );

create or replace function public.join_group_by_code(p_invite_code text)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_code text := regexp_replace(upper(trim(coalesce(p_invite_code, ''))), '\s+', '', 'g');
  v_room public.chat_rooms;
begin
  if v_me is null then
    raise exception 'Belum login. Silakan masuk akun Supabase terlebih dahulu.';
  end if;
  if v_code = '' then
    raise exception 'Masukkan kode undangan grup terlebih dahulu.';
  end if;

  select * into v_room
  from public.chat_rooms
  where is_group = true
    and invite_code is not null
    and regexp_replace(upper(trim(invite_code)), '\s+', '', 'g') = v_code
  limit 1;

  if v_room.id is null then
    raise exception 'Grup dengan kode "%" tidak ditemukan. Periksa kembali spasi atau huruf kodenya.', v_code;
  end if;

  insert into public.chat_members (room_id, user_id)
  values (v_room.id, v_me)
  on conflict (room_id, user_id) do nothing;

  return v_room;
end;
$$;

grant execute on function public.join_group_by_code(text) to authenticated;

-- 2. EXTEND MESSAGES FOR POLLS, VOICE NOTES, AND PINNING
alter table public.messages
  add column if not exists poll_data jsonb,
  add column if not exists is_pinned boolean not null default false,
  add column if not exists pinned_at timestamptz,
  add column if not exists audio_duration integer;

alter table public.messages drop constraint if exists messages_message_type_check;
alter table public.messages
  add constraint messages_message_type_check
  check (message_type in ('text', 'code', 'progress', 'poll', 'voice'));

alter table public.messages drop constraint if exists messages_attachment_type_check;
alter table public.messages
  add constraint messages_attachment_type_check
  check (attachment_type is null or attachment_type in ('image', 'file', 'code', 'audio'));

alter table public.messages drop constraint if exists messages_content_check;
alter table public.messages
  add constraint messages_content_check
  check (
    (
      char_length(coalesce(content, '')) > 0
      or attachment_url is not null
      or poll_data is not null
    )
    and char_length(coalesce(content, '')) <= 8000
  );

-- 3. POLL VOTES TABLE
create table if not exists public.poll_votes (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  option_index integer not null check (option_index >= 0 and option_index <= 4),
  created_at timestamptz not null default now(),
  unique (message_id, user_id)
);

create index if not exists poll_votes_message_idx on public.poll_votes (message_id);

alter table public.poll_votes enable row level security;
revoke all on public.poll_votes from anon;
grant select, insert, update, delete on public.poll_votes to authenticated;

drop policy if exists "Members can view poll votes" on public.poll_votes;
create policy "Members can view poll votes"
  on public.poll_votes for select to authenticated
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_id and public.is_room_member(m.room_id)
    )
  );

drop policy if exists "Members can cast poll votes" on public.poll_votes;
create policy "Members can cast poll votes"
  on public.poll_votes for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.messages m
      where m.id = message_id and m.message_type = 'poll' and public.is_room_member(m.room_id)
    )
  );

drop policy if exists "Users can update own poll vote" on public.poll_votes;
create policy "Users can update own poll vote"
  on public.poll_votes for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own poll vote" on public.poll_votes;
create policy "Users can delete own poll vote"
  on public.poll_votes for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 4. MESSAGE REACTIONS TABLE
create table if not exists public.message_reactions (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 12),
  created_at timestamptz not null default now(),
  unique (message_id, user_id, emoji)
);

create index if not exists message_reactions_message_idx on public.message_reactions (message_id);

alter table public.message_reactions enable row level security;
revoke all on public.message_reactions from anon;
grant select, insert, delete on public.message_reactions to authenticated;

drop policy if exists "Members can view message reactions" on public.message_reactions;
create policy "Members can view message reactions"
  on public.message_reactions for select to authenticated
  using (
    exists (
      select 1 from public.messages m
      where m.id = message_id and public.is_room_member(m.room_id)
    )
  );

drop policy if exists "Members can add reactions" on public.message_reactions;
create policy "Members can add reactions"
  on public.message_reactions for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.messages m
      where m.id = message_id and public.is_room_member(m.room_id)
    )
  );

drop policy if exists "Users can remove own reactions" on public.message_reactions;
create policy "Users can remove own reactions"
  on public.message_reactions for delete to authenticated
  using ((select auth.uid()) = user_id);

-- 5. PIN MESSAGE RPC (safe: only flips is_pinned, never allows editing content)
create or replace function public.toggle_pin_message(p_message_id uuid)
returns public.messages
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_msg public.messages;
begin
  if v_me is null then raise exception 'Belum login.'; end if;
  select * into v_msg from public.messages where id = p_message_id;
  if v_msg.id is null then raise exception 'Pesan tidak ditemukan.'; end if;
  if not public.is_room_member(v_msg.room_id) then raise exception 'Bukan anggota ruang.'; end if;

  update public.messages
    set is_pinned = not coalesce(is_pinned, false),
        pinned_at = case when not coalesce(is_pinned, false) then now() else null end
  where id = p_message_id
  returning * into v_msg;

  return v_msg;
end;
$$;

grant execute on function public.toggle_pin_message(uuid) to authenticated;

-- 6. UPDATE NOTIFICATION TRIGGER FOR POLL & VOICE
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

  if new.message_type = 'poll' then
    v_preview := '📊 Polling: ' || left(coalesce(new.poll_data->>'question', new.content, ''), 80);
  elsif new.message_type = 'voice' or new.attachment_type = 'audio' then
    v_preview := '🎤 Pesan suara';
  elsif new.attachment_type = 'image' then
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

-- 7. SUPABASE REALTIME
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'poll_votes'
  ) then
    alter publication supabase_realtime add table public.poll_votes;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'message_reactions'
  ) then
    alter publication supabase_realtime add table public.message_reactions;
  end if;
end;
$$;
