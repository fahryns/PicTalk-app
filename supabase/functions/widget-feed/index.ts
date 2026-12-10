import { corsHeaders, json, requireUser, userClient } from "../_shared/supabase.ts";

type Preference = {
  source: "all" | "friend" | "group";
  source_id: string | null;
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "GET" && req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  try {
    const client = userClient(req);
    const user = await requireUser(client);

    const { data: preferenceRow } = await client
      .from("widget_preferences")
      .select("source_kind, source_id")
      .eq("user_id", user.id)
      .maybeSingle();

    const preference: Preference = {
      source: (preferenceRow?.source_kind ?? "all") as Preference["source"],
      source_id: preferenceRow?.source_id ?? null,
    };

    let feed = client
      .from("photo_feed")
      .select(
        "id, conversation_id, conversation_kind, conversation_name, sender_id, sender_display_name, sender_username, sender_avatar_url, sender_last_seen_at, storage_path, thumb_path, caption, created_at, reaction_counts, my_reaction, comment_count",
      );

    // A friend source means the newest PAP in the 1:1 conversation with that
    // friend, not only photos they authored. Group photos from the same person
    // must not leak into a private friend widget.
    let directConversationId: string | null = null;
    if (preference.source === "friend" && preference.source_id) {
      const { data: direct } = await client
        .from("conversation_overview")
        .select("id")
        .eq("kind", "direct")
        .contains("peer", { id: preference.source_id })
        .maybeSingle();
      directConversationId = direct?.id ?? null;
    }

    if (preference.source === "group" && preference.source_id) {
      feed = feed.eq("conversation_id", preference.source_id);
    } else if (preference.source === "friend" && preference.source_id) {
      feed = feed.eq(
        "conversation_id",
        directConversationId ?? "00000000-0000-0000-0000-000000000000",
      );
    }

    const { data: photos, error: photoError } = await feed
      .order("created_at", { ascending: false })
      .limit(8);
    if (photoError) throw photoError;

    // Pick the newest photo that still has real media in storage. Old rows can
    // outlive their objects (failed cleanup); pointing the widget at one would
    // leave the home screen stuck on "Loading photo…" forever.
    let latest = photos?.[0] ?? null;
    let thumbUrl: string | null = null;
    for (const photo of photos ?? []) {
      for (const path of [photo.thumb_path, photo.storage_path]) {
        if (!path) continue;
        const { data: signed } = await client.storage
          .from("photos")
          .createSignedUrl(path, 60 * 60 * 6);
        if (signed?.signedUrl) {
          latest = photo;
          thumbUrl = signed.signedUrl;
          break;
        }
      }
      if (thumbUrl) break;
    }
    if (!thumbUrl) latest = null;

    let friendQuery = client
      .from("friend_overview")
      .select("user_id, username, display_name, avatar_url, last_seen_at")
      .order("display_name", { ascending: true })
      .limit(100);
    const { data: friends } = await friendQuery;

    const { data: groups } = await client
      .from("conversation_overview")
      .select("id, name, member_count, updated_at")
      .eq("kind", "group")
      .order("updated_at", { ascending: false })
      .limit(100);

    let sourceLabel = "All friends & groups";
    if (preference.source === "friend") {
      sourceLabel = (friends ?? []).find((f) =>
        f.user_id === preference.source_id
      )?.display_name ?? "Friend";
    } else if (preference.source === "group") {
      sourceLabel = (groups ?? []).find((g) =>
        g.id === preference.source_id
      )?.name ?? "Group";
    }

    return json({
      user_id: user.id,
      latest: latest
        ? {
          ...latest,
          thumb_url: thumbUrl,
          sender_display_name: latest.sender_display_name,
          time_label: latest.created_at,
        }
        : null,
      recent_count: photos?.length ?? 0,
      friends: (friends ?? []).map((friend) => ({
        id: friend.user_id,
        username: friend.username,
        display_name: friend.display_name,
        avatar_url: friend.avatar_url,
        online: friend.last_seen_at
          ? Date.now() - new Date(friend.last_seen_at).getTime() < 5 * 60_000
          : false,
      })),
      groups: (groups ?? []).map((group) => ({
        id: group.id,
        name: group.name ?? "Private group",
        member_count: group.member_count,
      })),
      preference: { ...preference, label: sourceLabel },
      generated_at: new Date().toISOString(),
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected error";
    const status = message === "Unauthorized" ? 401 : 400;
    return json({ error: message }, status);
  }
});
