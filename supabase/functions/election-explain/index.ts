// election-explain: a few short sentences from the AI about the election
// picture, for the State office and district secretaries only (verify_jwt
// on, and the caller must pass public.election_access()).
//
// Body: { "language": "ml" | "en", "scope": "state" | "district" | "seat",
//         "facts": { ...numbers and plain-English labels... } }
// Answer: { "text": "...", "cached": true|false }
//
// The AI only puts the given numbers into words; it must not add facts, name
// any voter, or mention community. The same facts in the same language are
// answered once and kept in public.election_notes.

import { createClient } from "npm:@supabase/supabase-js@2.58.0";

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

const GEMINI_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const MODEL = Deno.env.get("ELECTION_MODEL") ?? Deno.env.get("GEMINI_FALLBACK_MODEL") ?? "gemini-3.5-flash-lite";
const ROOT = "https://generativelanguage.googleapis.com/v1beta";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });

const SYSTEM = `You write for the leaders of CPI(M) Kerala, inside the party's own app.
You are given a few numbers about the next Kerala Assembly election: the chance of a majority, the seats LDF could get, what our workers noted on house visits, and so on. "We" and "our" mean LDF.
Put these numbers into plain words a busy leader understands at once.
Rules:
- Four or five short sentences, each under 15 words. At most 70 words in all. One idea per sentence.
- Use only the numbers and facts given. Add nothing from your own knowledge. No names of people.
- Always give the chance of a majority and the likely seats, with their low and high.
- Every number must stay with its own label as given; never pair a number with another label. Keep the % sign with every vote share.
- Indian number grouping is used (97,76,217 means about 98 lakh); you may say "about 98 lakh".
- Never mention religion, caste or community.
- Say that it is a chance, not a certainty, in one of the sentences, in a natural way.
- Simple words. No headings, no bullets, no markdown.
- {LANGUAGE}`;

const LANG: Record<string, string> = {
  ml: "Write in simple spoken Malayalam, the kind used in a party meeting. Keep LDF, UDF, NDA, AI as they are. Write numbers with digits.",
  en: "Write in simple English.",
};

async function ask(system: string, prompt: string): Promise<{ text: string; model: string }> {
  if (!GEMINI_KEY) throw new Error("GEMINI_API_KEY is not set");
  const body = { model: MODEL, input: prompt, system_instruction: system, store: false };
  const res = await fetch(`${ROOT}/interactions`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_KEY },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  const raw = await res.text();
  if (!res.ok) throw new Error(`Gemini ${res.status}: ${raw.slice(0, 300)}`);
  const r = JSON.parse(raw);
  let text = "";
  for (const s of r.steps ?? r.outputs ?? []) {
    if (s?.type !== "model_output") continue;
    let run = "";
    for (const c of s.content ?? []) if (c?.type === "text" && typeof c.text === "string") run += c.text;
    text = run;
  }
  if (!text && typeof r.output_text === "string") text = r.output_text;
  return { text: text.trim(), model: MODEL };
}

async function sha(s: string): Promise<string> {
  const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(h)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth } = await db.auth.getUser(jwt);
    if (!auth?.user) return reply({ error: "Sign in first." }, 401);
    // Only those who may see the picture.
    const user = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY") ?? adminKey(), {
      global: { headers: { Authorization: `Bearer ${jwt}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: allowed, error: accessError } = await user.rpc("election_access");
    if (accessError) return reply({ error: accessError.message }, 500);
    if (!allowed) return reply({ error: "Not for you." }, 403);

    const body = await req.json().catch(() => ({}));
    const language = body.language === "en" ? "en" : "ml";
    const scope = typeof body.scope === "string" ? body.scope : "state";
    const facts = body.facts && typeof body.facts === "object" ? body.facts : {};
    const lines = Object.entries(facts)
      .filter(([, v]) => v !== null && v !== undefined && `${v}`.length < 200)
      .map(([k, v]) => `${k}: ${v}`);
    if (lines.length === 0) return reply({ error: "No facts given." }, 400);
    const prompt = `Scope: ${scope}\n${lines.join("\n")}`;
    const key = await sha(`${language}|${MODEL}|${prompt}`);

    const { data: hit } = await db.from("election_notes").select("text").eq("key", key).maybeSingle();
    if (hit?.text) return reply({ text: hit.text, cached: true });

    const { text, model } = await ask(SYSTEM.replace("{LANGUAGE}", LANG[language]), prompt);
    if (!text) return reply({ error: "The AI gave no answer." }, 502);
    await db.from("election_notes").upsert({ key, language, text, model });
    return reply({ text, cached: false });
  } catch (e) {
    return reply({ error: `${(e as Error)?.message ?? e}` }, 500);
  }
});
