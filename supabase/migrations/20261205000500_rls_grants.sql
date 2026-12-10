-- ============================================================================
-- PicTalk · 0005 · Row level security and grants
-- The UI is never the security boundary.
-- ============================================================================

alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.friend_favorites enable row level security;
alter table public.conversations enable row level security;
alter table public.conversation_members enable row level security;
alter table public.photos enable row level security;
alter table public.photo_reactions enable row level security;
alter table public.comments enable row level security;
alter table public.notifications enable row level security;
alter table public.device_tokens enable row level security;
alter table public.widget_preferences enable row level security;

-- Profiles ------------------------------------------------------------------
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select to authenticated
  using (true);

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- Friendships ---------------------------------------------------------------
drop policy if exists friendships_select_participants on public.friendships;
create policy friendships_select_participants on public.friendships
  for select to authenticated
  using (auth.uid() in (requester_id, addressee_id));

drop policy if exists friendships_delete_participants on public.friendships;
create policy friendships_delete_participants on public.friendships
  for delete to authenticated
  using (auth.uid() in (requester_id, addressee_id));

-- Favorites -----------------------------------------------------------------
drop policy if exists friend_favorites_all_own on public.friend_favorites;
create policy friend_favorites_all_own on public.friend_favorites
  for all to authenticated
  using (owner_id = auth.uid())
  with check (
    owner_id = auth.uid()
    and friend_id <> auth.uid()
    and public.are_friends(friend_id)
  );

-- Conversations -------------------------------------------------------------
drop policy if exists conversations_select_member on public.conversations;
create policy conversations_select_member on public.conversations
  for select to authenticated
  using (public.is_conversation_member(id));

drop policy if exists conversations_update_manager on public.conversations;
create policy conversations_update_manager on public.conversations
  for update to authenticated
  using (kind = 'group' and public.is_conversation_manager(id))
  with check (kind = 'group' and public.is_conversation_manager(id));

-- Membership is managed only through security-definer RPCs.
drop policy if exists conversation_members_select_member on public.conversation_members;
create policy conversation_members_select_member on public.conversation_members
  for select to authenticated
  using (public.is_conversation_member(conversation_id));

-- Photos --------------------------------------------------------------------
drop policy if exists photos_select_member on public.photos;
create policy photos_select_member on public.photos
  for select to authenticated
  using (public.is_conversation_member(conversation_id));

drop policy if exists photos_insert_member on public.photos;
create policy photos_insert_member on public.photos
  for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_conversation_member(conversation_id)
  );

-- Photos are immutable after upload: caption and storage paths can only be
-- changed by deleting and re-uploading. No UPDATE policy or grant is issued.

drop policy if exists photos_delete_own on public.photos;
create policy photos_delete_own on public.photos
  for delete to authenticated
  using (sender_id = auth.uid());

-- Reactions -----------------------------------------------------------------
drop policy if exists photo_reactions_select_visible on public.photo_reactions;
create policy photo_reactions_select_visible on public.photo_reactions
  for select to authenticated
  using (public.can_view_photo(photo_id));

drop policy if exists photo_reactions_insert_own on public.photo_reactions;
create policy photo_reactions_insert_own on public.photo_reactions
  for insert to authenticated
  with check (user_id = auth.uid() and public.can_view_photo(photo_id));

drop policy if exists photo_reactions_update_own on public.photo_reactions;
create policy photo_reactions_update_own on public.photo_reactions
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid() and public.can_view_photo(photo_id));

drop policy if exists photo_reactions_delete_own on public.photo_reactions;
create policy photo_reactions_delete_own on public.photo_reactions
  for delete to authenticated
  using (user_id = auth.uid());

-- Comments ------------------------------------------------------------------
drop policy if exists comments_select_visible on public.comments;
create policy comments_select_visible on public.comments
  for select to authenticated
  using (public.can_view_photo(photo_id));

drop policy if exists comments_insert_own on public.comments;
create policy comments_insert_own on public.comments
  for insert to authenticated
  with check (author_id = auth.uid() and public.can_view_photo(photo_id));

drop policy if exists comments_update_own on public.comments;
create policy comments_update_own on public.comments
  for update to authenticated
  using (author_id = auth.uid())
  with check (author_id = auth.uid());

drop policy if exists comments_delete_permitted on public.comments;
create policy comments_delete_permitted on public.comments
  for delete to authenticated
  using (
    author_id = auth.uid()
    or exists (
      select 1 from public.photos p
      where p.id = comments.photo_id and p.sender_id = auth.uid()
    )
  );

-- Notifications -------------------------------------------------------------
drop policy if exists notifications_select_own on public.notifications;
create policy notifications_select_own on public.notifications
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists notifications_update_own on public.notifications;
create policy notifications_update_own on public.notifications
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists notifications_delete_own on public.notifications;
create policy notifications_delete_own on public.notifications
  for delete to authenticated
  using (user_id = auth.uid());

-- Device tokens -------------------------------------------------------------
drop policy if exists device_tokens_select_own on public.device_tokens;
create policy device_tokens_select_own on public.device_tokens
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists device_tokens_delete_own on public.device_tokens;
create policy device_tokens_delete_own on public.device_tokens
  for delete to authenticated
  using (user_id = auth.uid());

-- Widget preferences --------------------------------------------------------
-- Reads are direct; every write goes through set_widget_preference() so the
-- friend/group source can be validated.
drop policy if exists widget_preferences_all_own on public.widget_preferences;
drop policy if exists widget_preferences_select_own on public.widget_preferences;
create policy widget_preferences_select_own on public.widget_preferences
  for select to authenticated
  using (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- Grants. anon receives nothing.
-- ---------------------------------------------------------------------------
revoke all on table public.profiles from anon, authenticated;
revoke all on table public.friendships from anon, authenticated;
revoke all on table public.friend_favorites from anon, authenticated;
revoke all on table public.conversations from anon, authenticated;
revoke all on table public.conversation_members from anon, authenticated;
revoke all on table public.photos from anon, authenticated;
revoke all on table public.photo_reactions from anon, authenticated;
revoke all on table public.comments from anon, authenticated;
revoke all on table public.notifications from anon, authenticated;
revoke all on table public.device_tokens from anon, authenticated;
revoke all on table public.widget_preferences from anon, authenticated;

-- Only user-editable profile columns: streak/timestamps stay trigger-managed.
grant select on table public.profiles to authenticated;
grant update (username, display_name, avatar_url, bio, last_seen_at)
  on table public.profiles to authenticated;

grant select on table public.friendships to authenticated;
grant delete on table public.friendships to authenticated;
grant select, insert, update, delete on table public.friend_favorites to authenticated;
-- Managers rename groups; structural columns stay RPC-managed.
grant select on table public.conversations to authenticated;
grant update (name, avatar_url) on table public.conversations to authenticated;
grant select on table public.conversation_members to authenticated;
grant select, insert, delete on table public.photos to authenticated;
grant select, insert, update, delete on table public.photo_reactions to authenticated;
grant select, insert, update, delete on table public.comments to authenticated;
-- Notifications are read-only except for the unread flag.
grant select, delete on table public.notifications to authenticated;
grant update (is_read) on table public.notifications to authenticated;
grant select, delete on table public.device_tokens to authenticated;
grant select on table public.widget_preferences to authenticated;
