-- ============================================================================
-- PicTalk · 0003 · Membership-aware RPCs
-- All sensitive mutations run here so permissions cannot be bypassed by
-- calling PostgREST directly.
-- ============================================================================

-- Re-sending a previously rejected request should notify again.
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
  if tg_op = 'UPDATE' and old.status = 'pending' then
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
after insert or update of status on public.friendships
for each row execute function public.notify_friend_request();

-- ---------------------------------------------------------------------------
-- People search
-- ---------------------------------------------------------------------------
create or replace function public.search_people(p_term text)
returns table (
  user_id uuid,
  username text,
  display_name text,
  avatar_url text,
  bio text,
  last_seen_at timestamptz,
  streak_count integer,
  friendship_id uuid,
  friendship_status text,
  request_direction text
)
language sql
stable
security definer
set search_path = public
as $$
  select
    p.id,
    p.username,
    p.display_name,
    p.avatar_url,
    p.bio,
    p.last_seen_at,
    p.streak_count,
    f.id,
    f.status,
    case
      when f.requester_id = auth.uid() then 'outgoing'
      when f.addressee_id = auth.uid() then 'incoming'
      else null
    end
  from public.profiles p
  left join public.friendships f
    on (f.requester_id = auth.uid() and f.addressee_id = p.id)
    or (f.addressee_id = auth.uid() and f.requester_id = p.id)
  where auth.uid() is not null
    and p.id <> auth.uid()
    and char_length(trim(coalesce(p_term, ''))) >= 2
    and (
      p.username ilike '%' || trim(p_term) || '%'
      or p.display_name ilike '%' || trim(p_term) || '%'
    )
  order by
    case when p.username = lower(trim(p_term)) then 0 else 1 end,
    case when p.username ilike lower(trim(p_term)) || '%' then 0 else 1 end,
    p.display_name
  limit 30;
$$;

-- ---------------------------------------------------------------------------
-- Friendships
-- ---------------------------------------------------------------------------
create or replace function public.send_friend_request(p_target uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_id uuid;
  v_status text;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if p_target is null or p_target = v_me then
    raise exception 'Choose someone else to add.';
  end if;
  if not exists (select 1 from public.profiles where id = p_target) then
    raise exception 'That person could not be found.';
  end if;

  select id, status into v_id, v_status
  from public.friendships
  where (requester_id = v_me and addressee_id = p_target)
     or (requester_id = p_target and addressee_id = v_me)
  limit 1;

  if v_id is not null then
    if v_status = 'accepted' then
      raise exception 'You are already friends.';
    end if;
    if v_status = 'pending' then
      raise exception 'A friend request is already pending.';
    end if;
    if v_status = 'blocked' then
      raise exception 'You cannot send a request to this person.';
    end if;

    update public.friendships
      set requester_id = v_me,
          addressee_id = p_target,
          status = 'pending',
          created_at = now(),
          updated_at = now(),
          responded_at = null
      where id = v_id;
    return v_id;
  end if;

  insert into public.friendships (requester_id, addressee_id, status)
  values (v_me, p_target, 'pending')
  returning id into v_id;

  return v_id;
end;
$$;

create or replace function public.respond_friend_request(
  p_friendship uuid,
  p_accept boolean
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_row public.friendships%rowtype;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;

  select * into v_row from public.friendships where id = p_friendship;
  if not found then
    raise exception 'Friend request not found.';
  end if;
  if v_row.addressee_id <> v_me then
    raise exception 'Only the recipient can answer this request.';
  end if;
  if v_row.status <> 'pending' then
    raise exception 'This request has already been answered.';
  end if;

  update public.friendships
    set status = case when p_accept then 'accepted' else 'rejected' end,
        responded_at = now(),
        updated_at = now()
    where id = p_friendship;

  if p_accept then
    insert into public.friend_favorites (owner_id, friend_id)
    values (v_row.requester_id, v_row.addressee_id)
    on conflict do nothing;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- Direct conversations
-- ---------------------------------------------------------------------------
create or replace function public.get_or_create_direct_conversation(p_other uuid)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_key text;
  v_conversation uuid;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if p_other is null or p_other = v_me then
    raise exception 'Invalid conversation partner.';
  end if;
  if not public.are_friends(p_other) then
    raise exception 'You can only share with accepted friends.';
  end if;

  v_key := least(v_me::text, p_other::text) || ':' || greatest(v_me::text, p_other::text);

  select id into v_conversation
  from public.conversations where direct_key = v_key;

  if v_conversation is not null then
    return v_conversation;
  end if;

  begin
    insert into public.conversations (kind, direct_key, created_by)
    values ('direct', v_key, v_me)
    returning id into v_conversation;

    insert into public.conversation_members (conversation_id, user_id, role)
    values
      (v_conversation, v_me, 'owner'),
      (v_conversation, p_other, 'member');
  exception when unique_violation then
    select id into v_conversation
    from public.conversations where direct_key = v_key;
  end;

  return v_conversation;
end;
$$;

-- ---------------------------------------------------------------------------
-- Groups
-- ---------------------------------------------------------------------------
create or replace function public.create_group(
  p_name text,
  p_member_ids uuid[] default '{}'
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_name text := trim(coalesce(p_name, ''));
  v_ids uuid[];
  v_conversation uuid;
  v_member uuid;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if char_length(v_name) < 2 or char_length(v_name) > 50 then
    raise exception 'Group names must be 2 to 50 characters.';
  end if;

  select array_agg(distinct value)
    into v_ids
  from unnest(coalesce(p_member_ids, '{}'::uuid[])) as value
  where value <> v_me;

  if v_ids is not null and array_length(v_ids, 1) > 49 then
    raise exception 'Groups are limited to 50 people.';
  end if;

  if v_ids is not null then
    foreach v_member in array v_ids loop
      if not public.are_friends(v_member) then
        raise exception 'You can only add friends to a group.';
      end if;
    end loop;
  end if;

  insert into public.conversations (kind, name, created_by)
  values ('group', v_name, v_me)
  returning id into v_conversation;

  insert into public.conversation_members (conversation_id, user_id, role)
  values (v_conversation, v_me, 'owner');

  if v_ids is not null then
    insert into public.conversation_members (conversation_id, user_id, role)
    select v_conversation, value, 'member' from unnest(v_ids) as value;
  end if;

  return v_conversation;
end;
$$;

create or replace function public.add_group_members(
  p_conversation uuid,
  p_member_ids uuid[]
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_ids uuid[];
  v_member uuid;
  v_count integer;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if not public.is_conversation_manager(p_conversation) then
    raise exception 'Only group owners and admins can add members.';
  end if;
  if not exists (
    select 1 from public.conversations
    where id = p_conversation and kind = 'group'
  ) then
    raise exception 'Group not found.';
  end if;

  select array_agg(distinct value)
    into v_ids
  from unnest(coalesce(p_member_ids, '{}'::uuid[])) as value
  where value <> v_me;

  if v_ids is null then
    return;
  end if;

  select count(*) into v_count
  from public.conversation_members where conversation_id = p_conversation;

  if v_count + array_length(v_ids, 1) > 50 then
    raise exception 'Groups are limited to 50 people.';
  end if;

  foreach v_member in array v_ids loop
    if not public.are_friends(v_member) then
      raise exception 'You can only add friends to a group.';
    end if;
  end loop;

  insert into public.conversation_members (conversation_id, user_id, role)
  select p_conversation, value, 'member'
  from unnest(v_ids) as value
  on conflict do nothing;

  update public.conversations set updated_at = now() where id = p_conversation;
end;
$$;

create or replace function public.remove_group_member(
  p_conversation uuid,
  p_member uuid
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_my_role text;
  v_target_role text;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if p_member = v_me then
    raise exception 'Use Leave group to remove yourself.';
  end if;

  select role into v_my_role from public.conversation_members
  where conversation_id = p_conversation and user_id = v_me;
  select role into v_target_role from public.conversation_members
  where conversation_id = p_conversation and user_id = p_member;

  if v_my_role is null or v_my_role not in ('owner', 'admin') then
    raise exception 'Only group owners and admins can remove members.';
  end if;
  if v_target_role is null then
    raise exception 'That person is not in this group.';
  end if;
  if v_target_role = 'owner' then
    raise exception 'The group owner cannot be removed.';
  end if;
  if v_target_role = 'admin' and v_my_role <> 'owner' then
    raise exception 'Only the owner can remove an admin.';
  end if;

  delete from public.conversation_members
  where conversation_id = p_conversation and user_id = p_member;

  update public.conversations set updated_at = now() where id = p_conversation;
end;
$$;

create or replace function public.leave_group(p_conversation uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_role text;
  v_kind text;
  v_count integer;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;

  select c.kind, m.role into v_kind, v_role
  from public.conversation_members m
  join public.conversations c on c.id = m.conversation_id
  where m.conversation_id = p_conversation and m.user_id = v_me;

  if v_kind is null then
    raise exception 'You are not in this group.';
  end if;
  if v_kind <> 'group' then
    raise exception 'Direct conversations cannot be left.';
  end if;

  select count(*) into v_count
  from public.conversation_members where conversation_id = p_conversation;

  if v_role = 'owner' and v_count > 1 then
    raise exception 'Transfer ownership before leaving this group.';
  end if;

  delete from public.conversation_members
  where conversation_id = p_conversation and user_id = v_me;

  if v_count <= 1 then
    delete from public.conversations where id = p_conversation;
  end if;
end;
$$;

create or replace function public.set_group_member_role(
  p_conversation uuid,
  p_member uuid,
  p_role text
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
  if p_role not in ('admin', 'member') then
    raise exception 'Role must be admin or member.';
  end if;
  if not exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation and user_id = v_me and role = 'owner'
  ) then
    raise exception 'Only the group owner can change roles.';
  end if;
  if p_member = v_me then
    raise exception 'You cannot change your own role.';
  end if;
  if not exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation and user_id = p_member
  ) then
    raise exception 'That person is not in this group.';
  end if;

  update public.conversation_members
    set role = p_role
    where conversation_id = p_conversation and user_id = p_member;
end;
$$;

create or replace function public.transfer_group_ownership(
  p_conversation uuid,
  p_new_owner uuid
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
  if p_new_owner = v_me then
    return;
  end if;
  if not exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation and user_id = v_me and role = 'owner'
  ) then
    raise exception 'Only the group owner can transfer ownership.';
  end if;
  if not exists (
    select 1 from public.conversation_members
    where conversation_id = p_conversation and user_id = p_new_owner
  ) then
    raise exception 'That person is not in this group.';
  end if;

  update public.conversation_members
    set role = 'admin'
    where conversation_id = p_conversation and user_id = v_me;

  update public.conversation_members
    set role = 'owner'
    where conversation_id = p_conversation and user_id = p_new_owner;
end;
$$;

-- ---------------------------------------------------------------------------
-- Reactions and read receipts
-- ---------------------------------------------------------------------------
create or replace function public.toggle_reaction(p_photo uuid, p_emoji text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_existing text;
  v_result text;
  v_counts jsonb;
begin
  if v_me is null then
    raise exception 'Not authenticated';
  end if;
  if p_emoji not in ('❤️', '😂', '🔥', '😍', '👏') then
    raise exception 'Unsupported reaction.';
  end if;
  if not public.can_view_photo(p_photo) then
    raise exception 'You cannot react to this photo.';
  end if;

  select emoji into v_existing
  from public.photo_reactions
  where photo_id = p_photo and user_id = v_me;

  if v_existing = p_emoji then
    delete from public.photo_reactions
    where photo_id = p_photo and user_id = v_me;
    v_result := null;
  elsif v_existing is null then
    insert into public.photo_reactions (photo_id, user_id, emoji)
    values (p_photo, v_me, p_emoji);
    v_result := p_emoji;
  else
    update public.photo_reactions
      set emoji = p_emoji
      where photo_id = p_photo and user_id = v_me;
    v_result := p_emoji;
  end if;

  select coalesce(jsonb_object_agg(emoji, total), '{}'::jsonb)
    into v_counts
  from (
    select emoji, count(*)::int as total
    from public.photo_reactions
    where photo_id = p_photo
    group by emoji
  ) counts;

  return jsonb_build_object(
    'my_reaction', v_result,
    'counts', v_counts
  );
end;
$$;

create or replace function public.mark_conversation_read(p_conversation uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  update public.conversation_members
    set last_read_at = now()
    where conversation_id = p_conversation and user_id = auth.uid();
end;
$$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------
revoke all on function public.search_people(text) from public, anon;
revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.respond_friend_request(uuid, boolean) from public, anon;
revoke all on function public.get_or_create_direct_conversation(uuid) from public, anon;
revoke all on function public.create_group(text, uuid[]) from public, anon;
revoke all on function public.add_group_members(uuid, uuid[]) from public, anon;
revoke all on function public.remove_group_member(uuid, uuid) from public, anon;
revoke all on function public.leave_group(uuid) from public, anon;
revoke all on function public.set_group_member_role(uuid, uuid, text) from public, anon;
revoke all on function public.transfer_group_ownership(uuid, uuid) from public, anon;
revoke all on function public.toggle_reaction(uuid, text) from public, anon;
revoke all on function public.mark_conversation_read(uuid) from public, anon;

grant execute on function public.search_people(text) to authenticated;
grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;
grant execute on function public.get_or_create_direct_conversation(uuid) to authenticated;
grant execute on function public.create_group(text, uuid[]) to authenticated;
grant execute on function public.add_group_members(uuid, uuid[]) to authenticated;
grant execute on function public.remove_group_member(uuid, uuid) to authenticated;
grant execute on function public.leave_group(uuid) to authenticated;
grant execute on function public.set_group_member_role(uuid, uuid, text) to authenticated;
grant execute on function public.transfer_group_ownership(uuid, uuid) to authenticated;
grant execute on function public.toggle_reaction(uuid, text) to authenticated;
grant execute on function public.mark_conversation_read(uuid) to authenticated;
