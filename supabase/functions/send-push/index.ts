import { adminClient, corsHeaders, json } from "../_shared/supabase.ts";

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

function base64Url(input: Uint8Array | string): string {
  const bytes = typeof input === "string"
    ? new TextEncoder().encode(input)
    : input;
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary)
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replaceAll("=", "");
}

function pemToKey(pem: string): ArrayBuffer {
  const clean = pem
    .replace("-----BEGIN PRIVATE KEY-----", "")
    .replace("-----END PRIVATE KEY-----", "")
    .replaceAll(/\s/g, "");
  const binary = atob(clean);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

async function accessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64Url(JSON.stringify({
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const unsigned = `${header}.${claims}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToKey(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const jwt = `${unsigned}.${base64Url(new Uint8Array(signature))}`;

  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!response.ok) {
    throw new Error(`Google token exchange failed: ${await response.text()}`);
  }
  const payload = await response.json();
  return payload.access_token as string;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  try {
    const secret = Deno.env.get("PUSH_WEBHOOK_SECRET");
    if (!secret || req.headers.get("x-webhook-secret") !== secret) {
      return json({ error: "Forbidden" }, 403);
    }

    let body: any;
    try {
      body = await req.json();
    } catch (parseError) {
      const message = parseError instanceof Error ? parseError.message : "bad json";
      return json({ error: `Invalid request body: ${message}` }, 400);
    }
    const notification = body?.record ?? body;
    if (!notification?.id || !notification?.user_id) {
      return json({ error: "Invalid notification payload" }, 400);
    }
    if (notification.is_read === true) {
      return json({ skipped: "read" });
    }

    const rawAccount = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
    if (!rawAccount) throw new Error("FCM_SERVICE_ACCOUNT_JSON is missing");
    let account: ServiceAccount;
    try {
      account = JSON.parse(rawAccount) as ServiceAccount;
    } catch (parseError) {
      const message = parseError instanceof Error ? parseError.message : "bad json";
      throw new Error(`FCM_SERVICE_ACCOUNT_JSON is not valid JSON: ${message}`);
    }
    const projectId = Deno.env.get("FIREBASE_PROJECT_ID") ?? account.project_id;

    const admin = adminClient();
    const { data: tokens, error } = await admin
      .from("device_tokens")
      .select("token, platform")
      .eq("user_id", notification.user_id);
    if (error) throw error;
    if (!tokens?.length) return json({ sent: 0 });

    const token = await accessToken(account);
    const data: Record<string, string> = {
      notification_id: String(notification.id),
      type: String(notification.type ?? "photo"),
    };
    if (notification.photo_id) data.photo_id = String(notification.photo_id);
    if (notification.conversation_id) {
      data.conversation_id = String(notification.conversation_id);
    }
    if (notification.friendship_id) {
      data.friendship_id = String(notification.friendship_id);
    }

    const results = await Promise.allSettled(
      tokens.map(async (device) => {
        const response = await fetch(
          `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
          {
            method: "POST",
            headers: {
              Authorization: `Bearer ${token}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify({
              message: {
                token: device.token,
                notification: {
                  title: notification.title ?? "PicTalk",
                  body: notification.body ?? "You have new activity.",
                },
                data,
                android: {
                  priority: "HIGH",
                  notification: {
                    channel_id: "pictalk",
                    sound: "default",
                    default_vibrate_timings: true,
                  },
                },
              },
            }),
          },
        );

        if (!response.ok) {
          const text = await response.text();
          if (response.status === 404 || text.includes("UNREGISTERED")) {
            await admin.from("device_tokens").delete().eq("token", device.token);
          }
          throw new Error(text);
        }
        return response.json();
      }),
    );

    const sent = results.filter((r) => r.status === "fulfilled").length;
    const failures = results
      .filter((r): r is PromiseRejectedResult => r.status === "rejected")
      .map((r) => r.reason instanceof Error ? r.reason.message : String(r.reason));
    const payload: Record<string, unknown> = {
      sent,
      failed: results.length - sent,
    };
    if (failures.length > 0) payload.errors = failures.slice(0, 3);
    return json(payload);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Unexpected error";
    return json({ error: message }, 500);
  }
});
