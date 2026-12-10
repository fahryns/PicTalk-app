-- ============================================================================
-- PicTalk · 0001 · Core schema
-- Private photo sharing between friends and small groups.
-- ============================================================================

create extension if not exists pgcrypto;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique,
  display_name text not null,
  avatar_url text,
  bio text,
  streak_count integer not null default 0,
  last_pap_at timestamptz,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_username_format
    check (username ~ '^[a-z0-9](?:[a-z0-9._]{1,22})[a-z0-9]$'),
  constraint profiles_display_name_length
    check (char_length(display_name) between 2 and 40),
  constraint profiles_bio_length check (bio is null or char_length(bio) <= 240),
  constraint profiles_streak_non_negative check (streak_count >= 0)
);

create index if not exists profiles_last_seen_idx
  on public.profiles (last_seen_at desc);
create index if not exists profiles_display_name_idx
  on public.profiles (lower(display_name));

-- ---------------------------------------------------------------------------
-- friendships
-- ---------------------------------------------------------------------------
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles (id) on delete cascade,
  addressee_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'rejected', 'blocked')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  responded_at timestamptz,
  constraint friendships_not_self check (requester_id <> addressee_id)
);

create unique index if not exists friendships_unique_pair_idx
  on public.friendships (
    least(requester_id, addressee_id),
    greatest(requester_id, addressee_id)
  );
create index if not exists friendships_requester_idx
  on public.friendships (requester_id, status);
create index if not exists friendships_addressee_idx
  on public.friendships (addressee_id, status);

drop trigger if exists friendships_updated_at on public.friendships;
create trigger friendships_updated_at
before update on public.friendships
for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- friend_favorites
-- ---------------------------------------------------------------------------
create table if not exists public.friend_favorites (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  friend_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (owner_id, friend_id),
  constraint friend_favorites_not_self check (owner_id <> friend_id)
);

-- ---------------------------------------------------------------------------
-- conversations
-- ---------------------------------------------------------------------------
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('direct', 'group')),
  name text,
  avatar_url text,
  direct_key text unique,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint conversations_group_name check (
    kind = 'direct' or (name is not null and char_length(trim(name)) between 2 and 50)
  ),
  constraint conversations_direct_key check (
    (kind = 'direct' and direct_key is not null)
    or (kind = 'group' and direct_key is null)
  )
);

create index if not exists conversations_updated_idx
  on public.conversations (updated_at desc);
create index if not exists conversations_direct_key_idx
  on public.conversations (direct_key);

drop trigger if exists conversations_updated_at on public.conversations;
create trigger conversations_updated_at
before update on public.conversations
for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- conversation_members
-- ---------------------------------------------------------------------------
create table if not exists public.conversation_members (
  conversation_id uuid not null
    references public.conversations (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role text not null default 'member'
    check (role in ('owner', 'admin', 'member')),
  joined_at timestamptz not null default now(),
  last_read_at timestamptz,
  primary key (conversation_id, user_id)
);

create index if not exists conversation_members_user_idx
  on public.conversation_members (user_id);
create index if not exists conversation_members_conversation_idx
  on public.conversation_members (conversation_id, joined_at);

-- ---------------------------------------------------------------------------
-- photos
-- ---------------------------------------------------------------------------
create table if not exists public.photos (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null
    references public.conversations (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  storage_path text not null unique,
  thumb_path text not null unique,
  caption text,
  width integer check (width is null or width > 0),
  height integer check (height is null or height > 0),
  created_at timestamptz not null default now(),
  constraint photos_caption_length
    check (caption is null or char_length(caption) <= 300),
  constraint photos_paths_not_empty
    check (char_length(storage_path) > 0 and char_length(thumb_path) > 0)
);

create index if not exists photos_conversation_created_idx
  on public.photos (conversation_id, created_at desc);
create index if not exists photos_sender_created_idx
  on public.photos (sender_id, created_at desc);
create index if not exists photos_created_idx
  on public.photos (created_at desc);

-- ---------------------------------------------------------------------------
-- photo_reactions
-- ---------------------------------------------------------------------------
create table if not exists public.photo_reactions (
  photo_id uuid not null references public.photos (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  emoji text not null,
  created_at timestamptz not null default now(),
  primary key (photo_id, user_id),
  constraint photo_reactions_emoji_allowed
    check (emoji in ('❤️', '😂', '🔥', '😍', '👏'))
);

create index if not exists photo_reactions_photo_idx
  on public.photo_reactions (photo_id, emoji);

-- ---------------------------------------------------------------------------
-- comments
-- ---------------------------------------------------------------------------
create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  photo_id uuid not null references public.photos (id) on delete cascade,
  author_id uuid not null references public.profiles (id) on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint comments_body_length check (char_length(trim(body)) between 1 and 500)
);

create index if not exists comments_photo_created_idx
  on public.comments (photo_id, created_at);

drop trigger if exists comments_updated_at on public.comments;
create trigger comments_updated_at
before update on public.comments
for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- notifications
-- ---------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  actor_id uuid references public.profiles (id) on delete set null,
  type text not null check (
    type in (
      'friend_request', 'friend_accepted', 'photo', 'reaction', 'comment',
      'group_invite', 'group_member_removed'
    )
  ),
  title text not null,
  body text,
  photo_id uuid references public.photos (id) on delete set null,
  conversation_id uuid references public.conversations (id) on delete set null,
  friendship_id uuid references public.friendships (id) on delete set null,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_created_idx
  on public.notifications (user_id, created_at desc);
create index if not exists notifications_user_unread_idx
  on public.notifications (user_id, is_read) where is_read = false;

-- ---------------------------------------------------------------------------
-- device_tokens
-- ---------------------------------------------------------------------------
create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  platform text not null default 'android'
    check (platform in ('android', 'ios', 'web')),
  created_at timestamptz not null default now(),
  last_used_at timestamptz not null default now()
);

create index if not exists device_tokens_user_idx
  on public.device_tokens (user_id);

-- ---------------------------------------------------------------------------
-- widget_preferences
-- ---------------------------------------------------------------------------
create table if not exists public.widget_preferences (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  source_kind text not null default 'all'
    check (source_kind in ('all', 'friend', 'group')),
  source_id uuid,
  updated_at timestamptz not null default now(),
  constraint widget_preferences_source check (
    (source_kind = 'all' and source_id is null)
    or (source_kind in ('friend', 'group') and source_id is not null)
  )
);

drop trigger if exists widget_preferences_updated_at on public.widget_preferences;
create trigger widget_preferences_updated_at
before update on public.widget_preferences
for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Shared permission helpers (security definer to avoid recursive RLS)
-- ---------------------------------------------------------------------------
create or replace function public.is_conversation_member(p_conversation uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.conversation_members m
    where m.conversation_id = p_conversation
      and m.user_id = auth.uid()
  );
$$;

create or replace function public.is_conversation_manager(p_conversation uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.conversation_members m
    where m.conversation_id = p_conversation
      and m.user_id = auth.uid()
      and m.role in ('owner', 'admin')
  );
$$;

create or replace function public.are_friends(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and (
        (f.requester_id = auth.uid() and f.addressee_id = p_user)
        or (f.addressee_id = auth.uid() and f.requester_id = p_user)
      )
  );
$$;

create or replace function public.can_view_photo(p_photo uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.photos p
    join public.conversation_members m
      on m.conversation_id = p.conversation_id
    where p.id = p_photo and m.user_id = auth.uid()
  );
$$;

revoke all on function public.is_conversation_member(uuid) from public, anon;
revoke all on function public.is_conversation_manager(uuid) from public, anon;
revoke all on function public.are_friends(uuid) from public, anon;
revoke all on function public.can_view_photo(uuid) from public, anon;
grant execute on function public.is_conversation_member(uuid) to authenticated;
grant execute on function public.is_conversation_manager(uuid) to authenticated;
grant execute on function public.are_friends(uuid) to authenticated;
grant execute on function public.can_view_photo(uuid) to authenticated;
