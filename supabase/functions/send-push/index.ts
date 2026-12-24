// send-push: delivers push notifications through Firebase Cloud Messaging.
//
// Called by the database (pg_net trigger), never by the app:
//   { "type": "chat", "message_id": "..." }      a chat message was sent
//   { "type": "circular", "circular_id": "..." } a circular was addressed
//   { "type": "direct", "member_ids": [...], "title": "...", "body": "...", "data": {...} }
//       ("user_ids": [...] instead of or beside member_ids reaches DYFI / SFI
//       people, who log in without a party record)
//       a message the database already worded (meeting reminders, complaints,
//       tasks due). Only the database can send it: the call needs the secret.
// The words arrive in English. A phone whose app is in Malayalam
// (device_tokens.lang) gets them in Malayalam, see malayalam.ts.
// The trigger proves it is the database by sending the Vault secret in the
// x-push-secret header.
//
// Needs one secret set in Supabase (Edge Functions -> Secrets):
//   FCM_SERVICE_ACCOUNT = the whole JSON file from Firebase console ->
//   Project settings -> Service accounts -> Generate new private key.

import { createClient } from "npm:@supabase/supabase-js@2.58.0";
import { noticeInMalayalam } from "./malayalam.ts";

const CHANNEL_ID = "cpim_updates"; // same as the app's notification channel

function adminKey(): string {
  const keys = Deno.env.get("SUPABASE_SECRET_KEYS");
  if (keys) {
    try {
      const parsed = JSON.parse(keys);
      if (parsed?.default) return parsed.default as string;
    } catch (_) { /* fall back below */ }
  }
  return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
}

const db = createClient(Deno.env.get("SUPABASE_URL")!, adminKey(), {
  auth: { persistSession: false, autoRefreshToken: false },
});

// ------------------------------------------------------------ FCM sign-in

type ServiceAccount = { project_id: string; client_email: string; private_key: string };

let cachedToken: { value: string; expiresAt: number } | null = null;

function b64url(bytes: Uint8Array | string): string {
  const raw = typeof bytes === "string" ? new TextEncoder().encode(bytes) : bytes;
  let s = "";
  for (const b of raw) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** Short-lived Google access token for the FCM API, from the service account. */
async function fcmAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt - 60 > now) return cachedToken.value;

  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    der,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`)),
  );
  const jwt = `${header}.${claims}.${b64url(signature)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!res.ok) throw new Error(`Google sign-in failed: ${res.status} ${await res.text()}`);
  const json = await res.json();
  cachedToken = { value: json.access_token, expiresAt: now + (json.expires_in ?? 3600) };
  return cachedToken.value;
}

// --------------------------------------------------------------- recipients

type Push = {
  memberIds: string[];
  userIds?: string[];
  title: string;
  body: string;
  data: Record<string, string>;
  tag?: string;
  /** The body is a person's own message (chat): never translated. */
  typed?: boolean;
};

async function chatPush(messageId: string): Promise<Push | null> {
  const { data: msg } = await db
    .from("chat_messages")
    .select("id, thread_id, sender_id, body, image_path, deleted_at")
    .eq("id", messageId)
    .maybeSingle();
  if (!msg || msg.deleted_at) return null;

  const { data: thread } = await db
    .from("chat_threads")
    .select("id, kind, unit_id")
    .eq("id", msg.thread_id)
    .maybeSingle();
  if (!thread) return null;

  // Unit (committee/branch) chats: everyone holding a seat in that unit.
  // One-to-one chats: the people in the chat.
  let memberIds: string[] = [];
  let unitName: string | null = null;
  if (thread.kind === "unit" && thread.unit_id) {
    const { data: seats } = await db.from("seats").select("member_id").eq("unit_id", thread.unit_id);
    memberIds = (seats ?? []).map((s) => s.member_id as string);
    const { data: unit } = await db.from("units").select("name").eq("id", thread.unit_id).maybeSingle();
    unitName = unit?.name ?? null;
  } else {
    const { data: people } = await db.from("chat_participants").select("member_id").eq("thread_id", thread.id);
    memberIds = (people ?? []).map((p) => p.member_id as string);
  }
  memberIds = [...new Set(memberIds)].filter((id) => id !== msg.sender_id);

  const { data: sender } = await db.from("members").select("full_name").eq("id", msg.sender_id).maybeSingle();
  const who = sender?.full_name ?? "New message";
  const typed = !!(msg.body as string | null)?.trim();
  const text = (msg.body as string | null)?.trim() || (msg.image_path ? "📷 Photo" : "New message");

  return {
    memberIds,
    title: unitName ? `${who} · ${unitName}` : who,
    body: text.length > 180 ? `${text.slice(0, 177)}…` : text,
    data: { type: "chat", thread_id: thread.id, message_id: msg.id },
    tag: thread.id,
    typed,
  };
}

async function circularPush(circularId: string): Promise<Push | null> {
  const { data: c } = await db
    .from("circulars")
    .select("id, subject, urgent, from_unit_id, created_by, is_sample")
    .eq("id", circularId)
    .maybeSingle();
  if (!c || c.is_sample) return null;

  const { data: targets } = await db.from("circular_targets").select("unit_id").eq("circular_id", c.id);
  const unitIds = (targets ?? []).map((t) => t.unit_id as string);
  if (unitIds.length === 0) return null;

  // Circulars go to the secretary of each committee they are addressed to.
  const { data: seats } = await db
    .from("seats")
    .select("member_id")
    .in("unit_id", unitIds)
    .eq("role", "secretary");
  const memberIds = [...new Set((seats ?? []).map((s) => s.member_id as string))]
    .filter((id) => id !== c.created_by);

  const { data: from } = await db.from("units").select("name").eq("id", c.from_unit_id).maybeSingle();
  const fromName = from?.name ? ` from ${from.name}` : "";

  return {
    memberIds,
    title: c.urgent ? `Urgent circular${fromName}` : `New circular${fromName}`,
    body: c.subject ?? "",
    data: { type: "circular", circular_id: c.id },
  };
}

function directPush(body: Record<string, unknown>): Push | null {
  const ids = Array.isArray(body.member_ids) ? body.member_ids.filter((x) => typeof x === "string") as string[] : [];
  const users = Array.isArray(body.user_ids) ? body.user_ids.filter((x) => typeof x === "string") as string[] : [];
  const title = typeof body.title === "string" ? body.title : "";
  if ((ids.length === 0 && users.length === 0) || !title) return null;
  const data: Record<string, string> = {};
  if (body.data && typeof body.data === "object") {
    for (const [k, v] of Object.entries(body.data as Record<string, unknown>)) data[k] = String(v);
  }
  return {
    memberIds: [...new Set(ids)],
    userIds: [...new Set(users)],
    title,
    body: typeof body.body === "string" ? body.body : "",
    data,
    tag: data.meeting_id ?? data.complaint_id ?? data.task_id ?? data.programme_id,
  };
}

// ------------------------------------------------------------------ sending

/** Never the reason a notification is not sent: in doubt, English. */
function inMalayalam(push: Push): { title: string; body: string } {
  try {
    return { title: noticeInMalayalam(push.title), body: push.typed ? push.body : noticeInMalayalam(push.body) };
  } catch (error) {
    console.error("Malayalam failed", error);
    return { title: push.title, body: push.body };
  }
}

async function deliver(push: Push, sa: ServiceAccount) {
  if (push.memberIds.length === 0 && !push.userIds?.length) return { sent: 0, failed: 0, removed: 0, phones: 0 };

  const { data: members } = push.memberIds.length
    ? await db.from("members").select("user_id").in("id", push.memberIds)
    : { data: [] as { user_id: string | null }[] };
  const userIds = [...new Set([
    ...((members ?? []).map((m) => m.user_id).filter(Boolean) as string[]),
    ...(push.userIds ?? []),
  ])];
  if (userIds.length === 0) return { sent: 0, failed: 0, removed: 0, phones: 0 };

  const { data: rows, error } = await db.from("device_tokens").select("token, lang").in("user_id", userIds);
  if (error) throw new Error(`Phones not read: ${error.message}`);
  const tokens = (rows ?? []).map((r) => ({ token: r.token as string, lang: r.lang as string }));
  if (tokens.length === 0) return { sent: 0, failed: 0, removed: 0, phones: 0 };

  const english = { title: push.title, body: push.body };
  const words = { en: english, ml: tokens.some((t) => t.lang === "ml") ? inMalayalam(push) : english };

  const access = await fcmAccessToken(sa);
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  const dead: string[] = [];
  let sent = 0;
  let failed = 0;

  // 50 at a time keeps a big State-wide circular from opening too many connections.
  for (let i = 0; i < tokens.length; i += 50) {
    const batch = tokens.slice(i, i + 50);
    await Promise.all(batch.map(async ({ token, lang }) => {
      const res = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${access}` },
        body: JSON.stringify({
          message: {
            token,
            notification: lang === "ml" ? words.ml : words.en,
            data: push.data,
            android: {
              priority: "HIGH",
              notification: {
                channel_id: CHANNEL_ID,
                icon: "ic_stat_cpim",
                ...(push.tag ? { tag: push.tag } : {}),
              },
            },
          },
        }),
      });
      if (res.ok) {
        sent++;
        return;
      }
      failed++;
      const err = await res.text();
      // App uninstalled or token replaced: forget this phone.
      if (res.status === 404 || err.includes("UNREGISTERED") || err.includes("registration token")) {
        dead.push(token);
      } else {
        console.error("FCM error", res.status, err);
      }
    }));
  }

  if (dead.length) await db.from("device_tokens").delete().in("token", dead);
  return { sent, failed, removed: dead.length, phones: tokens.length };
}

// ------------------------------------------------------------------- server

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });

  const secret = req.headers.get("x-push-secret") ?? "";
  const { data: ok } = await db.rpc("push_webhook_secret_matches", { p_secret: secret });
  if (ok !== true) return new Response("Forbidden", { status: 403 });

  const rawAccount = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!rawAccount) {
    console.warn("FCM_SERVICE_ACCOUNT is not set: push skipped");
    return Response.json({ skipped: "FCM_SERVICE_ACCOUNT not set" });
  }

  try {
    const sa = JSON.parse(rawAccount) as ServiceAccount;
    const body = await req.json();
    let push: Push | null = null;
    if (body?.type === "chat" && body.message_id) push = await chatPush(body.message_id);
    if (body?.type === "circular" && body.circular_id) push = await circularPush(body.circular_id);
    if (body?.type === "direct") push = directPush(body);
    if (!push) return Response.json({ skipped: "nothing to send" });

    const result = await deliver(push, sa);
    console.log(JSON.stringify({ type: body.type, ...result }));
    return Response.json(result);
  } catch (error) {
    console.error("send-push failed", error);
    return Response.json({ error: String(error) }, { status: 500 });
  }
});
