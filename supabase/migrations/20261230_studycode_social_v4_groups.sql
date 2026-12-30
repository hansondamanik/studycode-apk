-- =====================================================================
-- StudyCode AI — Social & Group Management v4 Migration
-- Adds:
--   - chat_members.role ('admin' | 'member', default 'member')
--   - chat_rooms.description, avatar_url, only_admins_send, only_admins_edit
--   - Secure RLS policies for admin controls, kick/leave, & send restriction
--   - Atomic RPCs: reset_group_invite_code, set_group_member_role,
--                  kick_group_member, update_group_settings
--   - Realtime enabled on chat_rooms and chat_members
-- Safe to run multiple times (idempotent).
-- =====================================================================

-- 1. EXTEND chat_members WITH role
alter table public.chat_members
  add column if not exists role text not null default 'member';

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'chat_members_role_check'
  ) then
    alter table public.chat_members
      add constraint chat_members_role_check check (role in ('admin', 'member'));
  end if;
end;
$$;

-- Backfill: ensure every group creator is recorded as 'admin'
insert into public.chat_members (room_id, user_id, role)
select r.id, r.created_by, 'admin'
from public.chat_rooms r
where r.created_by is not null
on conflict (room_id, user_id) do update
  set role = 'admin';

-- 2. EXTEND chat_rooms WITH WhatsApp-style group settings
alter table public.chat_rooms
  add column if not exists description text default '',
  add column if not exists avatar_url text,
  add column if not exists only_admins_send boolean not null default false,
  add column if not exists only_admins_edit boolean not null default true;

-- 3. HELPER FUNCTIONS (security definer, anti-rekursi RLS)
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

create or replace function public.is_room_admin(p_room_id uuid)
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
      and cm.role = 'admin'
  )
  or exists (
    select 1
    from public.chat_rooms r
    where r.id = p_room_id
      and r.created_by = (select auth.uid())
  );
$$;

grant execute on function public.is_room_member(uuid) to authenticated;
grant execute on function public.is_room_admin(uuid) to authenticated;

-- 4. UPDATE create_group_room SO CREATOR IS ALWAYS 'admin'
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

  insert into public.chat_rooms (name, is_group, invite_code, created_by, only_admins_send, only_admins_edit)
  values (left(v_clean_name, 80), true, v_code, v_me, false, true)
  returning * into v_room;

  insert into public.chat_members (room_id, user_id, role)
  values (v_room.id, v_me, 'admin')
  on conflict (room_id, user_id) do update set role = 'admin';

  return v_room;
end;
$$;

-- 5. ADMIN & GROUP MANAGEMENT RPCS
create or replace function public.reset_group_invite_code(p_room_id uuid)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_room public.chat_rooms;
  v_code text;
begin
  if not public.is_room_admin(p_room_id) then
    raise exception 'Hanya Admin yang dapat mereset kode undangan.';
  end if;

  v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));

  update public.chat_rooms
    set invite_code = v_code
  where id = p_room_id and is_group = true
  returning * into v_room;

  if v_room.id is null then
    raise exception 'Grup tidak ditemukan.';
  end if;

  return v_room;
end;
$$;

create or replace function public.set_group_member_role(
  p_room_id uuid,
  p_target_user_id uuid,
  p_role text
)
returns public.chat_members
language plpgsql
security definer
set search_path = public
as $$
declare
  v_creator uuid;
  v_mem public.chat_members;
begin
  if p_role not in ('admin', 'member') then
    raise exception 'Role tidak valid.';
  end if;
  if not public.is_room_admin(p_room_id) then
    raise exception 'Hanya Admin yang dapat mengubah peran anggota.';
  end if;

  select created_by into v_creator from public.chat_rooms where id = p_room_id;
  if p_target_user_id = v_creator and p_role <> 'admin' then
    raise exception 'Pembuat utama grup tidak dapat diberhentikan sebagai Admin.';
  end if;

  update public.chat_members
    set role = p_role
  where room_id = p_room_id and user_id = p_target_user_id
  returning * into v_mem;

  if v_mem.room_id is null then
    raise exception 'Anggota tidak ditemukan di grup ini.';
  end if;

  return v_mem;
end;
$$;

create or replace function public.kick_group_member(
  p_room_id uuid,
  p_target_user_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_creator uuid;
begin
  if not public.is_room_admin(p_room_id) then
    raise exception 'Hanya Admin yang dapat mengeluarkan anggota.';
  end if;

  select created_by into v_creator from public.chat_rooms where id = p_room_id;
  if p_target_user_id = v_creator then
    raise exception 'Pembuat utama grup tidak dapat dikeluarkan.';
  end if;

  delete from public.chat_members
  where room_id = p_room_id and user_id = p_target_user_id;

  return true;
end;
$$;

create or replace function public.update_group_settings(
  p_room_id uuid,
  p_name text default null,
  p_description text default null,
  p_avatar_url text default null,
  p_only_admins_send boolean default null,
  p_only_admins_edit boolean default null
)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_room public.chat_rooms;
  v_is_admin boolean := public.is_room_admin(p_room_id);
begin
  select * into v_room from public.chat_rooms where id = p_room_id and is_group = true;
  if v_room.id is null then
    raise exception 'Grup tidak ditemukan.';
  end if;
  if not public.is_room_member(p_room_id) then
    raise exception 'Kamu bukan anggota grup ini.';
  end if;

  if (p_only_admins_send is not null or p_only_admins_edit is not null) and not v_is_admin then
    raise exception 'Hanya Admin yang dapat mengubah izin pengaturan grup.';
  end if;

  if (p_name is not null or p_description is not null or p_avatar_url is not null)
     and v_room.only_admins_edit and not v_is_admin then
    raise exception 'Hanya Admin yang dapat mengedit info grup ini.';
  end if;

  update public.chat_rooms
    set name = case when p_name is not null and char_length(trim(p_name)) >= 2 then left(trim(p_name), 80) else name end,
        description = case when p_description is not null then left(trim(p_description), 400) else description end,
        avatar_url = case when p_avatar_url is not null then nullif(trim(p_avatar_url), '') else avatar_url end,
        only_admins_send = coalesce(p_only_admins_send, only_admins_send),
        only_admins_edit = coalesce(p_only_admins_edit, only_admins_edit)
  where id = p_room_id
  returning * into v_room;

  return v_room;
end;
$$;

grant execute on function public.create_group_room(text) to authenticated;
grant execute on function public.reset_group_invite_code(uuid) to authenticated;
grant execute on function public.set_group_member_role(uuid, uuid, text) to authenticated;
grant execute on function public.kick_group_member(uuid, uuid) to authenticated;
grant execute on function public.update_group_settings(uuid, text, text, text, boolean, boolean) to authenticated;

-- 6. UPDATED RLS POLICIES (chat_rooms, chat_members, messages)
alter table public.chat_rooms enable row level security;
alter table public.chat_members enable row level security;
alter table public.messages enable row level security;

-- chat_rooms policies
drop policy if exists "Members can view their chat rooms" on public.chat_rooms;
drop policy if exists "Authenticated users can find group rooms by invite code" on public.chat_rooms;
drop policy if exists "Creators can update group rooms" on public.chat_rooms;
drop policy if exists "Admins or allowed members can update group rooms" on public.chat_rooms;

create policy "Members can view their chat rooms"
  on public.chat_rooms for select to authenticated
  using (
    public.is_room_member(id)
    or created_by = (select auth.uid())
    or (is_group = true and invite_code is not null)
  );

create policy "Admins or allowed members can update group rooms"
  on public.chat_rooms for update to authenticated
  using (
    public.is_room_admin(id)
    or (is_group = true and only_admins_edit = false and public.is_room_member(id))
  )
  with check (
    public.is_room_admin(id)
    or (is_group = true and only_admins_edit = false and public.is_room_member(id))
  );

-- chat_members policies
drop policy if exists "Members can view room participants" on public.chat_members;
drop policy if exists "Admins can update member roles" on public.chat_members;
drop policy if exists "Members can leave rooms" on public.chat_members;
drop policy if exists "Members can leave or admins can remove" on public.chat_members;

create policy "Members can view room participants"
  on public.chat_members for select to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_room_member(room_id)
  );

create policy "Admins can update member roles"
  on public.chat_members for update to authenticated
  using (public.is_room_admin(room_id))
  with check (public.is_room_admin(room_id) and role in ('admin', 'member'));

create policy "Members can leave or admins can remove"
  on public.chat_members for delete to authenticated
  using (
    user_id = (select auth.uid())
    or (
      public.is_room_admin(room_id)
      and not exists (
        select 1 from public.chat_rooms r
        where r.id = chat_members.room_id
          and r.created_by = chat_members.user_id
      )
    )
  );

-- messages policies (enforce only_admins_send!)
drop policy if exists "Members can send messages" on public.messages;
create policy "Members can send messages"
  on public.messages for insert to authenticated
  with check (
    sender_id = (select auth.uid())
    and exists (
      select 1
      from public.chat_members cm
      join public.chat_rooms r on r.id = cm.room_id
      where cm.room_id = messages.room_id
        and cm.user_id = (select auth.uid())
        and (
          coalesce(r.only_admins_send, false) = false
          or cm.role = 'admin'
          or r.created_by = (select auth.uid())
        )
    )
  );

-- 7. SUPABASE REALTIME FOR chat_rooms & chat_members
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'chat_rooms'
  ) then
    alter publication supabase_realtime add table public.chat_rooms;
  end if;

  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'chat_members'
  ) then
    alter publication supabase_realtime add table public.chat_members;
  end if;
end;
$$;
