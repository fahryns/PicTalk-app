-- ============================================================================
-- PicTalk · 0004 · Read models
-- Views are security_invoker so the underlying RLS policies still apply.
-- ============================================================================

create or replace view public.friend_overview
with (security_invoker = true)
as
select
  f.id as friendship_id,
  case
    when f.requester_id = auth.uid() then f.addressee_id
    else f.requester_id
  end as user_id,
  p.username,
  p.display_name,
  p.avatar_url,
  p.bio,
  p.streak_count,
  p.last_pap_at,
  p.last_seen_at,
  f.created_at as friends_since,
  exists (
    select 1 from public.friend_favorites fav
    where fav.owner_id = auth.uid()
      and fav.friend_id = p.id
  ) as is_favorite
from public.friendships f
join public.profiles p
  on p.id = case
    when f.requester_id = auth.uid() then f.addressee_id
    else f.requester_id
  end
where f.status = 'accepted'
  and auth.uid() in (f.requester_id, f.addressee_id);

create or replace view public.conversation_overview
with (security_invoker = true)
as
select
  c.id,
  c.kind,
  c.name,
  c.avatar_url,
  c.created_by,
  c.created_at,
  c.updated_at,
  cm.role as my_role,
  cm.last_read_at,
  (
    select count(*)::int from public.conversation_members cm2
    where cm2.conversation_id = c.id
  ) as member_count,
  (
    select count(*)::int
    from public.photos p
    where p.conversation_id = c.id
      and p.sender_id <> auth.uid()
      and p.created_at > coalesce(cm.last_read_at, cm.joined_at)
  ) as unread_count,
  latest.id as latest_photo_id,
  latest.thumb_path as latest_photo_thumb_path,
  latest.created_at as latest_photo_at,
  (
    select max(p.created_at) from public.photos p
    where p.conversation_id = c.id
  ) as last_photo_at,
  case
    when c.kind = 'direct' then (
      select jsonb_build_object(
        'id', peer.id,
        'username', peer.username,
        'display_name', peer.display_name,
        'avatar_url', peer.avatar_url,
        'bio', peer.bio,
        'streak_count', peer.streak_count,
        'last_seen_at', peer.last_seen_at
      )
      from public.conversation_members other
      join public.profiles peer on peer.id = other.user_id
      where other.conversation_id = c.id
        and other.user_id <> auth.uid()
      limit 1
    )
    else null
  end as peer
from public.conversations c
join public.conversation_members cm
  on cm.conversation_id = c.id and cm.user_id = auth.uid()
left join lateral (
  select p.id, p.thumb_path, p.created_at
  from public.photos p
  where p.conversation_id = c.id
  order by p.created_at desc
  limit 1
) latest on true;

create or replace view public.photo_feed
with (security_invoker = true)
as
select
  p.id,
  p.conversation_id,
  c.kind as conversation_kind,
  c.name as conversation_name,
  p.sender_id,
  sender.display_name as sender_display_name,
  sender.username as sender_username,
  sender.avatar_url as sender_avatar_url,
  sender.last_seen_at as sender_last_seen_at,
  p.storage_path,
  p.thumb_path,
  p.caption,
  p.width,
  p.height,
  p.created_at,
  coalesce((
    select jsonb_object_agg(r.emoji, r.total)
    from (
      select pr.emoji, count(*)::int as total
      from public.photo_reactions pr
      where pr.photo_id = p.id
      group by pr.emoji
    ) r
  ), '{}'::jsonb) as reaction_counts,
  (
    select pr.emoji from public.photo_reactions pr
    where pr.photo_id = p.id and pr.user_id = auth.uid()
    limit 1
  ) as my_reaction,
  (
    select count(*)::int from public.comments cm
    where cm.photo_id = p.id
  ) as comment_count
from public.photos p
join public.conversations c on c.id = p.conversation_id
join public.profiles sender on sender.id = p.sender_id
where public.is_conversation_member(p.conversation_id);

grant select on public.friend_overview to authenticated;
grant select on public.conversation_overview to authenticated;
grant select on public.photo_feed to authenticated;
