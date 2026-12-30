-- =====================================================================
-- StudyCode AI — Social & Chat RLS Fix Migration
-- Fixes: "new row violates row-level security policy for table messages"
--        and ensures creators / invite-code joiners are always in chat_members.
-- Safe to run multiple times (idempotent).
-- =====================================================================

-- 1. Backfill: pastikan semua pembuat ruang tercatat di chat_members
insert into public.chat_members (room_id, user_id)
select r.id, r.created_by
from public.chat_rooms r
where r.created_by is not null
on conflict (room_id, user_id) do nothing;

-- 2. Helper function (security definer, anti-rekursi RLS)
create or replace function public.is_room_member(p_room_id uuid)
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1
    from public.chat_members cm
    where cm.room_id = p_room_id
      and cm.user_id = (select auth.uid())
  );
$$;

grant execute on function public.is_room_member(uuid) to authenticated;

-- 3. Ensure RLS enabled & proper grants
alter table public.chat_rooms enable row level security;
alter table public.chat_members enable row level security;
alter table public.messages enable row level security;

revoke all on public.chat_rooms, public.chat_members, public.messages from anon;
grant select, insert, update, delete on public.chat_rooms to authenticated;
grant select, insert, update, delete on public.chat_members to authenticated;
grant select, insert, update, delete on public.messages to authenticated;

-- 4. CHAT_ROOMS policies (clean reset)
drop policy if exists "Members can view their chat rooms" on public.chat_rooms;
drop policy if exists "Authenticated users can find group rooms by invite code" on public.chat_rooms;
drop policy if exists "Users can create chat rooms" on public.chat_rooms;
drop policy if exists "Creators can update group rooms" on public.chat_rooms;
drop policy if exists "Creators can delete rooms" on public.chat_rooms;

create policy "Members can view their chat rooms"
  on public.chat_rooms for select to authenticated
  using (
    public.is_room_member(id)
    or created_by = (select auth.uid())
    or (is_group = true and invite_code is not null)
  );

create policy "Users can create chat rooms"
  on public.chat_rooms for insert to authenticated
  with check ((select auth.uid()) = created_by);

create policy "Creators can update group rooms"
  on public.chat_rooms for update to authenticated
  using ((select auth.uid()) = created_by)
  with check ((select auth.uid()) = created_by);

create policy "Creators can delete rooms"
  on public.chat_rooms for delete to authenticated
  using ((select auth.uid()) = created_by);

-- 5. CHAT_MEMBERS policies (clean reset)
drop policy if exists "Members can view room participants" on public.chat_members;
drop policy if exists "Users can add themselves when creating room" on public.chat_members;
drop policy if exists "Users can join group rooms with invite code" on public.chat_members;
drop policy if exists "Members can leave rooms" on public.chat_members;

create policy "Members can view room participants"
  on public.chat_members for select to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_room_member(room_id)
  );

create policy "Users can join or create room membership"
  on public.chat_members for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.chat_rooms r
      where r.id = room_id
        and (
          r.created_by = (select auth.uid())
          or (r.is_group = true and r.invite_code is not null)
        )
    )
  );

create policy "Members can leave rooms"
  on public.chat_members for delete to authenticated
  using (user_id = (select auth.uid()));

-- 6. MESSAGES policies (clean reset — SELECT, INSERT, UPDATE, DELETE)
drop policy if exists "Members can read room messages" on public.messages;
drop policy if exists "Members can send messages" on public.messages;
drop policy if exists "Members can update room messages" on public.messages;
drop policy if exists "Senders can delete own messages" on public.messages;

create policy "Members can read room messages"
  on public.messages for select to authenticated
  using (
    exists (
      select 1
      from public.chat_members cm
      where cm.room_id = messages.room_id
        and cm.user_id = (select auth.uid())
    )
  );

create policy "Members can send messages"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1
      from public.chat_members cm
      where cm.room_id = messages.room_id
        and cm.user_id = (select auth.uid())
    )
  );

create policy "Members can update room messages"
  on public.messages for update to authenticated
  using (
    exists (
      select 1
      from public.chat_members cm
      where cm.room_id = messages.room_id
        and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.chat_members cm
      where cm.room_id = messages.room_id
        and cm.user_id = (select auth.uid())
    )
  );

create policy "Senders can delete own messages"
  on public.messages for delete to authenticated
  using (sender_id = (select auth.uid()));

-- 7. Atomic RPCs: selalu daftarkan user ke chat_members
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
  if v_me is null then raise exception 'Belum login.'; end if;
  if char_length(v_clean_name) < 2 then raise exception 'Nama grup minimal 2 karakter.'; end if;

  v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  insert into public.chat_rooms (name, is_group, invite_code, created_by)
  values (left(v_clean_name, 80), true, v_code, v_me)
  returning * into v_room;

  insert into public.chat_members (room_id, user_id)
  values (v_room.id, v_me)
  on conflict (room_id, user_id) do nothing;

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
  v_code text := regexp_replace(upper(trim(coalesce(p_invite_code, ''))), '\s+', '', 'g');
  v_room public.chat_rooms;
begin
  if v_me is null then raise exception 'Belum login.'; end if;
  if v_code = '' then raise exception 'Masukkan kode undangan grup terlebih dahulu.'; end if;

  select * into v_room
  from public.chat_rooms
  where is_group = true
    and invite_code is not null
    and regexp_replace(upper(trim(invite_code)), '\s+', '', 'g') = v_code
  limit 1;

  if v_room.id is null then
    raise exception 'Grup dengan kode "%" tidak ditemukan.', v_code;
  end if;

  insert into public.chat_members (room_id, user_id)
  values (v_room.id, v_me)
  on conflict (room_id, user_id) do nothing;

  return v_room;
end;
$$;

grant execute on function public.create_group_room(text) to authenticated;
grant execute on function public.join_group_by_code(text) to authenticated;
