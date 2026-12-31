-- Tighten direct table access that bypassed the guarded RPC paths.

drop policy if exists "Members can view their chat rooms" on public.chat_rooms;
drop policy if exists "Authenticated users can find group rooms by invite code" on public.chat_rooms;
create policy "Members can view their chat rooms"
  on public.chat_rooms for select to authenticated
  using (
    public.is_room_member(id)
    or created_by = (select auth.uid())
  );

drop policy if exists "Users can join or create room membership" on public.chat_members;
drop policy if exists "Users can join group rooms with invite code" on public.chat_members;
drop policy if exists "Users can add themselves when creating room" on public.chat_members;
create policy "Users can add themselves when creating room"
  on public.chat_members for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.chat_rooms r
      where r.id = room_id
        and r.created_by = (select auth.uid())
    )
  );

update public.chat_rooms
set invite_code = upper(replace(gen_random_uuid()::text, '-', ''))
where is_group = true
  and invite_code is not null;

create or replace function public.create_group_room(p_name text)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_clean_name text := trim(coalesce(p_name, ''));
  v_room public.chat_rooms;
begin
  if v_me is null then raise exception 'Belum login.'; end if;
  if char_length(v_clean_name) < 2 then raise exception 'Nama grup minimal 2 karakter.'; end if;

  insert into public.chat_rooms (name, is_group, invite_code, created_by, only_admins_send, only_admins_edit)
  values (
    left(v_clean_name, 80),
    true,
    upper(replace(gen_random_uuid()::text, '-', '')),
    v_me,
    false,
    true
  )
  returning * into v_room;

  insert into public.chat_members (room_id, user_id, role)
  values (v_room.id, v_me, 'admin')
  on conflict (room_id, user_id) do update set role = 'admin';

  return v_room;
end;
$$;

create or replace function public.reset_group_invite_code(p_room_id uuid)
returns public.chat_rooms
language plpgsql
security definer
set search_path = public
as $$
declare
  v_room public.chat_rooms;
begin
  if not public.is_room_admin(p_room_id) then
    raise exception 'Hanya Admin yang dapat mereset kode undangan.';
  end if;

  update public.chat_rooms
    set invite_code = upper(replace(gen_random_uuid()::text, '-', ''))
  where id = p_room_id and is_group = true
  returning * into v_room;

  if v_room.id is null then
    raise exception 'Grup tidak ditemukan.';
  end if;

  return v_room;
end;
$$;

drop policy if exists "Members can update room messages" on public.messages;
revoke update on public.messages from authenticated;

drop policy if exists "Admins or allowed members can update group rooms" on public.chat_rooms;
drop policy if exists "Creators can update group rooms" on public.chat_rooms;
revoke update on public.chat_rooms from authenticated;

revoke update on public.friendships from authenticated;
grant update (status) on public.friendships to authenticated;

insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-attachments', 'chat-attachments', false, 10485760)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit;

update public.messages
set attachment_url = regexp_replace(
  attachment_url,
  '^https?://[^/]+/storage/v1/object/public/chat-attachments/',
  ''
)
where attachment_url ~ '^https?://[^/]+/storage/v1/object/public/chat-attachments/';

drop policy if exists "Public can view chat attachments" on storage.objects;
drop policy if exists "Room members can read chat attachments" on storage.objects;
create policy "Room members can read chat attachments"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'chat-attachments'
    and storage.filename(name) ~* '^[0-9a-f-]{36}_[a-z0-9._-]+$'
    and exists (
      select 1
      from public.chat_members cm
      where cm.room_id::text = left(storage.filename(name), 36)
        and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "Authenticated users can upload chat attachments" on storage.objects;
create policy "Room members can upload chat attachments"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'chat-attachments'
    and (storage.foldername(name))[1] = (select auth.uid())::text
    and storage.filename(name) ~* '^[0-9a-f-]{36}_[a-z0-9._-]+$'
    and exists (
      select 1
      from public.chat_members cm
      where cm.room_id::text = left(storage.filename(name), 36)
        and cm.user_id = (select auth.uid())
    )
    and exists (
      select 1
      from public.chat_rooms r
      where r.id::text = left(storage.filename(name), 36)
        and (
          coalesce(r.only_admins_send, false) = false
          or public.is_room_admin(r.id)
        )
    )
  );
