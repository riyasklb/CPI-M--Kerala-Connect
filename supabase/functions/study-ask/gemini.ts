// Small Gemini API helpers shared by the Study Centre functions.
// Text answers use the Interactions API (the current Gemini API; the older
// generateContent API is being migrated away from). Embeddings use
// batchEmbedContents with gemini-embedding-2.
// The key is the GEMINI_API_KEY secret; model names can be changed with the
// GEMINI_MODEL and GEMINI_EMBED_MODEL secrets without a code change.

export const GEMINI_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
export const CHAT_MODEL = Deno.env.get("GEMINI_MODEL") ?? "gemini-4-hydrogen";
export const EMBED_MODEL = Deno.env.get("GEMINI_EMBED_MODEL") ?? "gemini-embedding-2";
/// Used when the main model is overloaded ("high demand").
export const FALLBACK_MODEL = Deno.env.get("GEMINI_FALLBACK_MODEL") ?? "gemini-3.5-flash-lite";
export const EMBED_DIM = 768;
const ROOT = "https://generativelanguage.googleapis.com/v1beta";

export class GeminiError extends Error {
  constructor(message: string, public status = 500) {
    super(message);
  }
  /// The GEMINI_API_KEY secret is missing.
  get notSetUp() {
    return this.status === 499;
  }
  /// Quota or rate limit reached (free tier limits, or too many requests).
  get limited() {
    return this.status === 429;
  }
  /// The model is overloaded for the moment, or did not answer in time.
  get busy() {
    return this.status === 503 || this.status === 500 || this.status === 504;
  }
}

/// One request to the Gemini API, given up after `timeoutMs` (a slow call
/// must never run an edge function past its time limit).
export async function call(path: string, body: unknown, timeoutMs = 45_000): Promise<any> {
  if (!GEMINI_KEY) throw new GeminiError("GEMINI_API_KEY is not set", 499);
  let res: Response;
  try {
    res = await fetch(`${ROOT}/${path}`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_KEY },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(Math.max(1_000, timeoutMs)),
    });
  } catch (e) {
    const name = (e as { name?: string })?.name;
    if (name === "TimeoutError" || name === "AbortError") {
      throw new GeminiError(`Gemini did not answer within ${Math.round(timeoutMs / 1000)} s`, 504);
    }
    throw e;
  }
  const text = await res.text();
  if (!res.ok) throw new GeminiError(`Gemini ${res.status}: ${text.slice(0, 500)}`, res.status);
  return JSON.parse(text);
}

function normalize(v: number[]): number[] {
  const n = Math.sqrt(v.reduce((s, x) => s + x * x, 0)) || 1;
  return v.map((x) => x / n);
}

/// Passages per minute sent for embedding. The free tier allows 100 a minute;
/// raise STUDY_EMBED_PER_MIN once billing is on.
const EMBED_PER_MIN = Number(Deno.env.get("STUDY_EMBED_PER_MIN") ?? "90");
const sent: { at: number; n: number }[] = [];

async function pace(n: number) {
  for (;;) {
    const now = Date.now();
    while (sent.length && now - sent[0].at > 60_000) sent.shift();
    const used = sent.reduce((s, x) => s + x.n, 0);
    if (used + n <= EMBED_PER_MIN || sent.length === 0) break;
    await new Promise((r) => setTimeout(r, 60_000 - (now - sent[0].at) + 250));
  }
  sent.push({ at: Date.now(), n });
}

/// Embeds passages ("doc", with their title) or a question ("query").
export async function embed(texts: string[], kind: "doc" | "query", titles?: string[]): Promise<number[][]> {
  const v2 = !EMBED_MODEL.includes("001");
  const out: number[][] = [];
  const size = Math.max(1, Math.min(45, EMBED_PER_MIN));
  for (let i = 0; i < texts.length; i += size) {
    const part = texts.slice(i, i + size);
    await pace(part.length);
    const requests = part.map((t, j) => {
      const title = titles?.[i + j] || "none";
      const text = v2
        ? (kind === "query" ? `task: search result | query: ${t}` : `title: ${title} | text: ${t}`)
        : t;
      return {
        model: `models/${EMBED_MODEL}`,
        content: { parts: [{ text }] },
        output_dimensionality: EMBED_DIM,
        ...(v2 ? {} : { taskType: kind === "query" ? "RETRIEVAL_QUERY" : "RETRIEVAL_DOCUMENT", ...(kind === "doc" ? { title } : {}) }),
      };
    });
    const r = await call(`models/${EMBED_MODEL}:batchEmbedContents`, { requests });
    for (const e of r.embeddings ?? []) out.push(normalize(e.values));
  }
  if (out.length !== texts.length) throw new GeminiError("Embedding count mismatch");
  return out;
}

export const vec = (v: number[]) => `[${v.map((x) => x.toFixed(6)).join(",")}]`;

export type Citation = { url: string; title: string; start: number; end: number };
export type Gen = {
  text: string;
  citations: Citation[];
  queries: string[];
  tokensIn: number;
  tokensOut: number;
  raw: any;
};

function num(...xs: unknown[]): number {
  for (const x of xs) if (typeof x === "number") return x;
  return 0;
}

/// One model call through the Interactions API. `json` asks for a JSON reply
/// matching the schema; `search` turns on Google Search.
export async function generate(opts: {
  system: string;
  prompt: string;
  json?: Record<string, unknown>;
  search?: boolean;
  model?: string;
  timeoutMs?: number;
}): Promise<Gen> {
  const timeoutMs = opts.timeoutMs ?? 45_000;
  const body: Record<string, unknown> = {
    model: opts.model ?? CHAT_MODEL,
    input: opts.prompt,
    system_instruction: opts.system,
    store: false,
  };
  if (opts.json) body.response_format = { type: "text", mime_type: "application/json", schema: opts.json };
  if (opts.search) body.tools = [{ type: "google_search" }];
  let r: any;
  try {
    r = await call("interactions", body, timeoutMs);
  } catch (e) {
    // Main model busy, too slow, or at its limit (the free tier allows only a
    // few requests a day on the main model): try once with the lighter model,
    // which has its own, larger allowance.
    if (!(e instanceof GeminiError && (e.busy || e.limited)) || body.model === FALLBACK_MODEL) throw e;
    r = await call("interactions", { ...body, model: FALLBACK_MODEL }, Math.min(timeoutMs, 30_000));
  }

  const steps: any[] = r.steps ?? r.outputs ?? [];
  let text = "";
  const citations: Citation[] = [];
  const queries: string[] = [];
  for (const s of steps) {
    if (s?.type === "google_search_call") {
      for (const q of s.arguments?.queries ?? []) if (typeof q === "string") queries.push(q);
    }
    if (s?.type === "model_output") {
      // Only the last run of model output is the answer.
      let runText = "";
      const runCites: Citation[] = [];
      for (const c of s.content ?? []) {
        if (c?.type !== "text" || typeof c.text !== "string") continue;
        const base = runText.length;
        for (const a of c.annotations ?? []) {
          if (a?.type === "url_citation" && a.url) {
            runCites.push({
              url: a.url,
              title: a.title ?? "",
              start: base + num(a.start_index),
              end: base + num(a.end_index, a.start_index),
            });
          }
        }
        runText += c.text;
      }
      text = runText;
      citations.splice(0, citations.length, ...runCites);
    }
  }
  if (!text && typeof r.output_text === "string") text = r.output_text;
  const u = r.usage ?? {};
  return {
    text,
    citations,
    queries,
    tokensIn: num(u.total_input_tokens, u.input_tokens, u.prompt_tokens),
    tokensOut: num(u.total_output_tokens, u.output_tokens) + num(u.total_thought_tokens, u.thought_tokens),
    raw: r,
  };
}
