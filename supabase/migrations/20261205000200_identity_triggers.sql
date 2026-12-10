-- ============================================================================
-- PicTalk · 0002 · Identity, notifications and activity triggers
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Create a profile for every auth user. Usernames are normalised and made
-- unique here so a sign-up can never leave an account without a profile.
-- ---------------------------------------------------------------------------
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

  if char_length(v_username) < 3 then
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

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

create or replace function public.profiles_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.username := lower(trim(new.username));
  new.display_name := trim(new.display_name);
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at
before update on public.profiles
for each row execute function public.profiles_updated_at();

-- ---------------------------------------------------------------------------
-- Notification helpers
-- ---------------------------------------------------------------------------
create or replace function public.notify_friend_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
begin
  if new.status <> 'pending' then
    return new;
  end if;
  select display_name into v_name from public.profiles where id = new.requester_id;
  insert into public.notifications (
    user_id, actor_id, type, title, body, friendship_id
  ) values (
    new.addressee_id,
    new.requester_id,
    'friend_request',
    coalesce(v_name, 'Someone') || ' sent you a friend request',
    'Open Requests to accept or reject.',
    new.id
  );
  return new;
end;
$$;

drop trigger if exists notify_friend_request_trigger on public.friendships;
create trigger notify_friend_request_trigger
after insert on public.friendships
for each row execute function public.notify_friend_request();

create or replace function public.notify_friend_accepted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
begin
  if new.status = 'accepted' and old.status = 'pending' then
    select display_name into v_name from public.profiles where id = new.addressee_id;
    insert into public.notifications (
      user_id, actor_id, type, title, body, friendship_id
    ) values (
      new.requester_id,
      new.addressee_id,
      'friend_accepted',
      coalesce(v_name, 'Someone') || ' accepted your friend request',
      'You can now share private PAPs.',
      new.id
    );
  end if;
  return new;
end;
$$;

drop trigger if exists notify_friend_accepted_trigger on public.friendships;
create trigger notify_friend_accepted_trigger
after update on public.friendships
for each row execute function public.notify_friend_accepted();

-- ---------------------------------------------------------------------------
-- New photo: notify members, bump the sender's streak, wake conversations.
-- ---------------------------------------------------------------------------
create or replace function public.notify_new_photo()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender text;
  v_today date := (now() at time zone 'utc')::date;
  v_last date;
  v_streak integer;
  v_member record;
begin
  select display_name, streak_count, last_pap_at
    into v_sender, v_streak, v_last
  from public.profiles where id = new.sender_id;

  if v_last is null then
    update public.profiles
      set streak_count = 1, last_pap_at = now()
      where id = new.sender_id;
  elsif (v_last at time zone 'utc')::date = v_today then
    update public.profiles set last_pap_at = now() where id = new.sender_id;
  elsif (v_last at time zone 'utc')::date = v_today - 1 then
    update public.profiles
      set streak_count = v_streak + 1, last_pap_at = now()
      where id = new.sender_id;
  else
    update public.profiles
      set streak_count = 1, last_pap_at = now()
      where id = new.sender_id;
  end if;

  update public.conversations
    set updated_at = now()
    where id = new.conversation_id;

  for v_member in
    select user_id from public.conversation_members
    where conversation_id = new.conversation_id and user_id <> new.sender_id
  loop
    insert into public.notifications (
      user_id, actor_id, type, title, body, photo_id, conversation_id
    ) values (
      v_member.user_id,
      new.sender_id,
      'photo',
      coalesce(v_sender, 'A friend') || ' shared a new PAP',
      coalesce(new.caption, 'Tap to see the photo.'),
      new.id,
      new.conversation_id
    );
  end loop;

  return new;
end;
$$;

drop trigger if exists notify_new_photo_trigger on public.photos;
create trigger notify_new_photo_trigger
after insert on public.photos
for each row execute function public.notify_new_photo();

-- ---------------------------------------------------------------------------
-- Reactions and comments
-- ---------------------------------------------------------------------------
create or replace function public.notify_new_reaction()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender uuid;
  v_actor text;
begin
  select sender_id into v_sender from public.photos where id = new.photo_id;
  if v_sender is null or v_sender = new.user_id then
    return new;
  end if;
  select display_name into v_actor from public.profiles where id = new.user_id;
  insert into public.notifications (
    user_id, actor_id, type, title, body, photo_id
  ) values (
    v_sender,
    new.user_id,
    'reaction',
    coalesce(v_actor, 'Someone') || ' reacted ' || new.emoji || ' to your PAP',
    null,
    new.photo_id
  );
  return new;
end;
$$;

drop trigger if exists notify_new_reaction_trigger on public.photo_reactions;
create trigger notify_new_reaction_trigger
after insert on public.photo_reactions
for each row execute function public.notify_new_reaction();

create or replace function public.notify_new_comment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender uuid;
  v_actor text;
begin
  select sender_id into v_sender from public.photos where id = new.photo_id;
  if v_sender is null or v_sender = new.author_id then
    return new;
  end if;
  select display_name into v_actor from public.profiles where id = new.author_id;
  insert into public.notifications (
    user_id, actor_id, type, title, body, photo_id
  ) values (
    v_sender,
    new.author_id,
    'comment',
    coalesce(v_actor, 'Someone') || ' commented on your PAP',
    left(new.body, 120),
    new.photo_id
  );
  return new;
end;
$$;

drop trigger if exists notify_new_comment_trigger on public.comments;
create trigger notify_new_comment_trigger
after insert on public.comments
for each row execute function public.notify_new_comment();

-- ---------------------------------------------------------------------------
-- Group membership events
-- ---------------------------------------------------------------------------
create or replace function public.notify_group_member_added()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_kind text;
  v_group text;
  v_actor text;
begin
  if auth.uid() is null or new.user_id = auth.uid() then
    return new;
  end if;

  select kind, name into v_kind, v_group
  from public.conversations where id = new.conversation_id;

  if v_kind <> 'group' then
    return new;
  end if;

  select display_name into v_actor from public.profiles where id = auth.uid();

  insert into public.notifications (
    user_id, actor_id, type, title, body, conversation_id
  ) values (
    new.user_id,
    auth.uid(),
    'group_invite',
    coalesce(v_actor, 'A friend') || ' added you to ' || coalesce(v_group, 'a group'),
    'Open the group to see the latest PAPs.',
    new.conversation_id
  );
  return new;
end;
$$;

drop trigger if exists notify_group_member_added_trigger on public.conversation_members;
create trigger notify_group_member_added_trigger
after insert on public.conversation_members
for each row execute function public.notify_group_member_added();

create or replace function public.notify_group_member_removed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_kind text;
  v_group text;
begin
  if auth.uid() is null or old.user_id = auth.uid() then
    return old;
  end if;

  select kind, name into v_kind, v_group
  from public.conversations where id = old.conversation_id;

  if v_kind <> 'group' then
    return old;
  end if;

  insert into public.notifications (
    user_id, actor_id, type, title, body, conversation_id
  ) values (
    old.user_id,
    auth.uid(),
    'group_member_removed',
    'You were removed from ' || coalesce(v_group, 'a group'),
    null,
    old.conversation_id
  );
  return old;
end;
$$;

drop trigger if exists notify_group_member_removed_trigger on public.conversation_members;
create trigger notify_group_member_removed_trigger
after delete on public.conversation_members
for each row execute function public.notify_group_member_removed();

-- ---------------------------------------------------------------------------
-- Username availability
-- ---------------------------------------------------------------------------
create or replace function public.is_username_available(p_username text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select not exists (
    select 1 from public.profiles
    where username = lower(trim(p_username))
  );
$$;

-- Registration runs before there is a session, so anonymous callers must be
-- able to check availability. The function only returns a boolean.
revoke all on function public.is_username_available(text) from public;
grant execute on function public.is_username_available(text) to anon, authenticated;
