create table if not exists public.studycode_user_data (
  user_id uuid primary key references auth.users (id) on delete cascade,
  payload jsonb not null default '{"version":1,"localStorage":{},"attachments":[]}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.studycode_user_data enable row level security;
revoke all on table public.studycode_user_data from anon, authenticated;
grant select, insert, update on table public.studycode_user_data to authenticated;

drop policy if exists "Users can read their StudyCode data" on public.studycode_user_data;
create policy "Users can read their StudyCode data"
  on public.studycode_user_data for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can create their StudyCode data" on public.studycode_user_data;
create policy "Users can create their StudyCode data"
  on public.studycode_user_data for insert to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update their StudyCode data" on public.studycode_user_data;
create policy "Users can update their StudyCode data"
  on public.studycode_user_data for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

insert into storage.buckets (id, name, public, file_size_limit)
values ('studycode-user-files', 'studycode-user-files', false, 14680064)
on conflict (id) do update
  set public = false,
      file_size_limit = excluded.file_size_limit;

drop policy if exists "Users can read their StudyCode files" on storage.objects;
create policy "Users can read their StudyCode files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'studycode-user-files'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

drop policy if exists "Users can upload their StudyCode files" on storage.objects;
create policy "Users can upload their StudyCode files"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'studycode-user-files'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

drop policy if exists "Users can update their StudyCode files" on storage.objects;
create policy "Users can update their StudyCode files"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'studycode-user-files'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  )
  with check (
    bucket_id = 'studycode-user-files'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );

drop policy if exists "Users can delete their StudyCode files" on storage.objects;
create policy "Users can delete their StudyCode files"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'studycode-user-files'
    and (storage.foldername(name))[1] = (select auth.uid()::text)
  );
