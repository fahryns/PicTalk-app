-- ============================================================================
-- PicTalk · 0007 · Realtime, device tokens and widget preferences
-- ============================================================================

do $$
declare
  v_table text;
begin
  foreach v_table in array array[
    'photos', 'photo_reactions', 'comments', 'friendships',
    'conversations', 'conversation_members', 'notifications'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end;
$$;

alter table public.notifications replica identity full;
alter table public.photo_reactions replica identity full;
alter table public.conversation_members replica identity full;

-- FCM token registration -----------------------------------------------------
create or replace function public.register_device_token(
  p_token text,
  p_platform text default 'android'
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if p_token is null or char_length(p_token) < 10 then
    raise exception 'Invalid device token.';
  end if;
  if p_platform not in ('android', 'ios', 'web') then
    raise exception 'Invalid platform.';
  end if;

  delete from public.device_tokens
  where token = p_token and user_id <> v_me;

  insert into public.device_tokens (user_id, token, platform, last_used_at)
  values (v_me, p_token, p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        last_used_at = now();
end;
$$;

create or replace function public.unregister_device_token(p_token text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;
  delete from public.device_tokens
  where token = p_token and user_id = auth.uid();
end;
$$;

revoke all on function public.register_device_token(text, text) from public, anon;
revoke all on function public.unregister_device_token(text) from public, anon;
grant execute on function public.register_device_token(text, text) to authenticated;
grant execute on function public.unregister_device_token(text) to authenticated;

-- Widget source preferences --------------------------------------------------
create or replace function public.set_widget_preference(
  p_source text,
  p_source_id uuid default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if p_source not in ('all', 'friend', 'group') then
    raise exception 'Invalid widget source.';
  end if;
  if p_source = 'all' and p_source_id is not null then
    raise exception 'All sources do not take an id.';
  end if;
  if p_source <> 'all' and p_source_id is null then
    raise exception 'Choose a friend or group.';
  end if;
  if p_source = 'friend' and not public.are_friends(p_source_id) then
    raise exception 'Widget friend source must be a friend.';
  end if;
  if p_source = 'group' and not exists (
    select 1 from public.conversation_members
    where conversation_id = p_source_id
      and user_id = v_me
      and role in ('owner', 'admin', 'member')
  ) then
    raise exception 'Widget group source must be one of your groups.';
  end if;

  insert into public.widget_preferences (user_id, source_kind, source_id, updated_at)
  values (v_me, p_source, p_source_id, now())
  on conflict (user_id) do update
    set source_kind = excluded.source_kind,
        source_id = excluded.source_id,
        updated_at = now();
end;
$$;

revoke all on function public.set_widget_preference(text, uuid) from public, anon;
grant execute on function public.set_widget_preference(text, uuid) to authenticated;
