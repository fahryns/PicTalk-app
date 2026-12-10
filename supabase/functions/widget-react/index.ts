import { corsHeaders, json, requireUser, userClient } from "../_shared/supabase.ts";

const ALLOWED = new Set(["❤️", "😂", "🔥", "😍", "👏"]);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization) return json({ error: "Unauthorized" }, 401);

    const body = await req.json();
    const photoId = String(body?.photo_id ?? "");
    const emoji = String(body?.emoji ?? "");
    if (!photoId || !ALLOWED.has(emoji)) {
      return json({ error: "Invalid photo or reaction" }, 400);
    }

    const client = userClient(req);
    await requireUser(client);

    const { data, error } = await client.rpc("toggle_reaction", {
      p_photo: photoId,
      p_emoji: emoji,
    });
    if (error) throw error;

    return json(data);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected error";
    const status = message === "Unauthorized" ? 401 : 400;
    return json({ error: message }, status);
  }
});
