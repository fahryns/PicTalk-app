-- ============================================================================
-- PicTalk · 0009 · Comment realtime + stricter validation
-- ============================================================================

-- Presence changes must reach friends promptly. `profiles.last_seen_at` is
-- updated every two minutes while a device is active, so friends can flip
-- between online and offline without reopening the app.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'profiles'
  ) then
    alter publication supabase_realtime add table public.profiles;
  end if;
end;
$$;

-- Comment inserts/deletes must carry the previous row so the per-PAP realtime
-- subscription can filter deletes by photo_id and other devices update fast.
alter table public.comments replica identity full;

-- The feed and comment list both read by (photo_id, created_at).
create index if not exists comments_photo_created_idx
  on public.comments (photo_id, created_at);

-- Usernames may be two characters. Keep the same character rules as the app:
-- start/end alphanumeric, dots and underscores only in the middle.
alter table public.profiles
  drop constraint if exists profiles_username_format;

alter table public.profiles
  add constraint profiles_username_format
  check (username ~ '^[a-z0-9](?:[a-z0-9._]{0,22})[a-z0-9]$');

-- Keep sign-up profile creation aligned with the new minimum. A two-character
-- username from the app must survive instead of being replaced by a generated
-- fallback.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_username text;
  v_display_name text;
  v_suffix integer := 0;
begin
  v_username := lower(
    coalesce(
      nullif(trim(v_meta ->> 'username'), ''),
      nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
      'pictalk'
    )
  );
  v_username := regexp_replace(v_username, '[^a-z0-9._]', '', 'g');
  v_username := left(trim(both '._' from v_username), 24);

  if char_length(v_username) < 2 then
    v_username := 'pic' || substr(replace(new.id::text, '-', ''), 1, 5);
  end if;

  while exists (select 1 from public.profiles where username = v_username) loop
    v_suffix := v_suffix + 1;
    v_username := left(v_username, 18) || v_suffix::text;
  end loop;

  v_display_name := trim(coalesce(nullif(v_meta ->> 'display_name', ''), v_username));
  if char_length(v_display_name) < 2 then
    v_display_name := 'PicTalk user';
  end if;
  v_display_name := left(v_display_name, 40);

  insert into public.profiles (id, username, display_name, last_seen_at)
  values (new.id, v_username, v_display_name, now())
  on conflict (id) do nothing;

  return new;
end;
$$;
