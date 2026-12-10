-- ============================================================================
-- PicTalk · 0006 · Private storage
-- photos path: {conversation_id}/{user_id}/{photo_id}.jpg
-- avatar path: {user_id}/avatar-{timestamp}.jpg
-- ============================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('photos', 'photos', false, 10485760, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = excluded.public,
      file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create or replace function public.storage_path_conversation(p_name text)
returns uuid
language plpgsql
stable
set search_path = public
as $$
declare
  parts text[];
begin
  parts := storage.foldername(p_name);
  if parts is null or array_length(parts, 1) < 2 then
    return null;
  end if;
  if parts[1] !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    return null;
  end if;
  return parts[1]::uuid;
exception when others then
  return null;
end;
$$;

create or replace function public.storage_path_owned_by_me(p_name text)
returns boolean
language plpgsql
stable
set search_path = public
as $$
declare
  parts text[];
begin
  parts := storage.foldername(p_name);
  if parts is null or array_length(parts, 1) < 2 then
    return false;
  end if;
  return parts[2] = auth.uid()::text;
end;
$$;

revoke all on function public.storage_path_conversation(text) from public, anon;
revoke all on function public.storage_path_owned_by_me(text) from public, anon;
grant execute on function public.storage_path_conversation(text) to authenticated;
grant execute on function public.storage_path_owned_by_me(text) to authenticated;

-- Private photos ------------------------------------------------------------
drop policy if exists pictalk_photos_read on storage.objects;
create policy pictalk_photos_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'photos'
    and public.is_conversation_member(public.storage_path_conversation(name))
  );

drop policy if exists pictalk_photos_insert on storage.objects;
create policy pictalk_photos_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'photos'
    and public.storage_path_owned_by_me(name)
    and public.is_conversation_member(public.storage_path_conversation(name))
  );

drop policy if exists pictalk_photos_update on storage.objects;
create policy pictalk_photos_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'photos'
    and public.storage_path_owned_by_me(name)
    and public.is_conversation_member(public.storage_path_conversation(name))
  )
  with check (
    bucket_id = 'photos'
    and public.storage_path_owned_by_me(name)
    and public.is_conversation_member(public.storage_path_conversation(name))
  );

drop policy if exists pictalk_photos_delete on storage.objects;
create policy pictalk_photos_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'photos'
    and public.storage_path_owned_by_me(name)
  );

-- Public avatars, writable only by their owner -------------------------------
drop policy if exists pictalk_avatars_read on storage.objects;
create policy pictalk_avatars_read on storage.objects
  for select to public
  using (bucket_id = 'avatars');

drop policy if exists pictalk_avatars_insert on storage.objects;
create policy pictalk_avatars_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists pictalk_avatars_update on storage.objects;
create policy pictalk_avatars_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists pictalk_avatars_delete on storage.objects;
create policy pictalk_avatars_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
