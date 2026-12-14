// study-ask: the Study Centre's study assistant (concept note flow 8, with the
// owner's 14 Dec change).
//
// 1. Look in the party library: find the passages closest in meaning to the
//    question, and let Gemini answer ONLY from them, citing [n]. The answer is
//    kept only if every citation points at a passage it was given.
// 2. If the library has nothing, research the open web with Google Search and
//    answer with the web sources. The app shows this clearly as "not from the
//    party library, not party-approved, AI can make mistakes".
// 3. If the web has nothing either (or web search is not available), answer
//    from the model's own general knowledge, like ChatGPT. The app shows this
//    as "from AI's general knowledge: no sources, may be wrong".
// 5. Every question and answer is logged in study_questions.
//
// 4. Questions belong to a chat (study_chats). Follow-up questions are read
//    with the last turns of the chat, so "what did he do in 1957?" works.
//    The member chooses the answer language: as the question, Malayalam or
//    English.
//
// Called by signed-in members (verify_jwt on).
// Body: { "question": "...", "chat_id"?: uuid, "language"?: "auto" | "ml" | "en" }.

import { createClient } from "npm:@supabase/supabase-js@2.58.0";
import { CHAT_MODEL, Citation, embed, FALLBACK_MODEL, generate, GeminiError, vec } from "./gemini.ts";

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

const DAILY_LIMIT = Number(Deno.env.get("STUDY_ASK_DAILY_LIMIT") ?? "20");
const MIN_SIMILARITY = Number(Deno.env.get("STUDY_ASK_MIN_SIMILARITY") ?? "0.5");
const PASSAGES = 8;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const reply = (body: unknown, status = 200) => Response.json(body, { status, headers: cors });

const isMalayalam = (s: string) => /[ഀ-ൿ]/.test(s);

const LIBRARY_SYSTEM = `You are the Study Assistant of CPI(M) Kerala Connect, the party's members' app.
You answer ONLY from the numbered library passages you are given. These are approved party documents.
Rules:
- Use only facts stated in the passages. Do not add anything from your own knowledge.
- End every sentence or bullet that states a fact with the number of the passage it comes from, like [2] or [1][3].
- If the passages answer only part of the question, answer that part and say in one sentence what the library does not cover.
- If the passages contain nothing relevant to the question, set "found" to false and leave "answer" empty. Never guess.
- {LANGUAGE}
- {FORMAT}`;

const WEB_SYSTEM = `You are the Study Assistant of CPI(M) Kerala Connect, the party's members' app.
The party library had nothing on this question, so you are researching it on the web with Google Search.
Rules:
- Base the answer on what the search results say. Do not invent facts, dates, numbers or quotes.
- Never present anything as the party's official position unless a source from the party itself says so, and then say which source.
- If sources disagree, say so briefly. If you cannot find a reliable answer, say that you could not find one.
- {LANGUAGE}
- {FORMAT}`;

const AI_SYSTEM = `You are the Study Assistant of CPI(M) Kerala Connect, the party's members' app: a well-read study companion for party members.
The party library has nothing on this question and web search is not available, so you answer from your own general knowledge.
Rules:
- Answer helpfully and clearly from what you know of history, politics, economics, Marxist theory, Kerala and India.
- Be honest about uncertainty. If you are not sure of a fact, date, name or number, say so. Never invent quotations, statistics, page numbers or the text of documents.
- If the question asks what a particular party document says (for example a Congress resolution or report) and you do not reliably know its text, say that the document is not yet readable in the library, then give only what is generally known about it, clearly as background.
- Never present your answer as the party's official position or decision.
- Your knowledge has a cut-off date. For recent events, say that it may be out of date.
- {LANGUAGE}
- {FORMAT}`;

const FORMAT_RULE = "Write like a good chat assistant: start with a direct answer in one or two sentences; then, where it helps, short bullet points (lines starting with '- ') or numbered steps ('1. '), with key names and terms in **bold**. Use a short heading (a line starting with '### ') only in long answers. No tables. At most about 300 words.";

type Lang = "auto" | "ml" | "en";
const languageRule = (lang: Lang) =>
  lang === "ml"
    ? "Reply in Malayalam, in Malayalam script, whatever language the question is in. Keep names of documents as they are."
    : lang === "en"
    ? "Reply in English, whatever language the question is in."
    : "Reply in the language of the question. If the question is in Malayalam or in Malayalam written in English letters (Manglish), reply in Malayalam script. Otherwise reply in English.";
const withLanguage = (system: string, lang: Lang) =>
  system.replace("{LANGUAGE}", languageRule(lang)).replace("{FORMAT}", FORMAT_RULE);

type Turn = { question: string; answer: string };

type Passage = { n: number; chunk_id: number; item_id: string; page: number; body: string; similarity: number };

/// Members ask in Malayalam, English or Manglish (Malayalam in English
/// letters), often as a follow-up ("when did he die?"). The light model turns
/// the question, read with the last turns of the chat, into one standalone
/// question and a short search query in both English and Malayalam script,
/// so the library search finds documents in either language. For a new chat
/// it also names the chat.
async function readQuestion(question: string, history: Turn[], needTitle: boolean) {
  const context = history.length
    ? "Conversation so far:\n" + history.map((t) => `Member: ${t.question}\nAssistant: ${t.answer}`).join("\n") + "\n\n"
    : "";
  try {
    const g = await generate({
      model: FALLBACK_MODEL,
      timeoutMs: 20_000,
      system: "You help search a library of Indian Communist Party (CPI(M)) documents in English and Malayalam. " +
        "Manglish is Malayalam written in English letters (for example 'bhooparishkaranam' = ഭൂപരിഷ്കരണം, land reform). " +
        "Given the member's new question (and the conversation so far, if any), return: " +
        "'standalone': the new question rewritten so it makes sense on its own (replace he, she, it, that and similar with what they refer to), in the language of the question; " +
        "'english' and 'malayalam': the key terms as a short English query and a short Malayalam-script query; " +
        "'title': a short name for the conversation, 2 to 6 words, in the language of the question. Do not answer the question.",
      prompt: `${context}New question: ${question}`,
      json: {
        type: "object",
        properties: {
          standalone: { type: "string" },
          english: { type: "string" },
          malayalam: { type: "string" },
          title: { type: "string" },
        },
        required: ["standalone", "english", "malayalam", "title"],
      },
    });
    const r = JSON.parse(g.text);
    const standalone = typeof r.standalone === "string" && r.standalone.trim() ? r.standalone.trim() : question;
    return {
      standalone,
      search: [standalone, r.english, r.malayalam].filter((x) => typeof x === "string" && x.trim()).join("\n"),
      title: needTitle && typeof r.title === "string" ? r.title.trim().slice(0, 80) : "",
    };
  } catch (_) {
    return { standalone: question, search: question, title: "" }; // the plain question still works for most searches
  }
}

let lastBest = 0;
let lastSearch = "";

async function findPassages(search: string): Promise<Passage[]> {
  lastSearch = search;
  const [q] = await embed([lastSearch], "query");
  const { data, error } = await db.rpc("study_match_chunks", { p_embedding: vec(q), p_count: 16 });
  if (error) throw error;
  lastBest = data?.[0]?.similarity ?? 0;
  const seen = new Set<string>();
  const out: Passage[] = [];
  for (const c of data ?? []) {
    if (c.similarity < MIN_SIMILARITY) continue;
    const key = `${c.item_id}:${c.page}:${c.body.slice(0, 60)}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push({ n: out.length + 1, ...c });
    if (out.length >= PASSAGES) break;
  }
  return out;
}

/// Renumbers citations [a][b] in the order they first appear, 1..k, and keeps
/// only those that point at something real. Returns null if any is invalid.
function renumber(answer: string, valid: Set<number>): { text: string; order: number[] } | null {
  const order: number[] = [];
  let bad = false;
  const text = answer.replace(/\[(\d+)\]/g, (_, d) => {
    const n = Number(d);
    if (!valid.has(n)) {
      bad = true;
      return "";
    }
    if (!order.includes(n)) order.push(n);
    return `[${order.indexOf(n) + 1}]`;
  });
  return bad ? null : { text: text.replace(/[ \t]+([.,;:])/g, "$1").trim(), order };
}

async function libraryAnswer(question: string, passages: Passage[], lang: Lang, timeoutMs = 45_000) {
  const ids = [...new Set(passages.map((p) => p.item_id))];
  const { data: items } = await db.from("study_items")
    .select("id, title, section, subtype, kind, file_path, year").in("id", ids);
  const byId = new Map((items ?? []).map((i: any) => [i.id, i]));
  const prompt = passages.map((p) => {
    const it: any = byId.get(p.item_id);
    const where = p.page ? `page ${p.page}` : "details";
    return `[${p.n}] ${it?.title ?? "Document"} (${where})\n${p.body}`;
  }).join("\n\n") + `\n\nQuestion: ${question}`;

  const g = await generate({
    system: withLanguage(LIBRARY_SYSTEM, lang),
    prompt,
    timeoutMs,
    json: {
      type: "object",
      properties: { found: { type: "boolean" }, answer: { type: "string" } },
      required: ["found", "answer"],
    },
  });
  let parsed: { found?: boolean; answer?: string } = {};
  try {
    parsed = JSON.parse(g.text);
  } catch (_) { /* treated as not found */ }
  const answer = (parsed.answer ?? "").trim();
  if (!parsed.found || !answer) return { ok: false as const, g };
  const fixed = renumber(answer, new Set(passages.map((p) => p.n)));
  if (!fixed || fixed.order.length === 0) return { ok: false as const, g };

  const sources = fixed.order.map((n, k) => {
    const p = passages.find((x) => x.n === n)!;
    const it: any = byId.get(p.item_id) ?? {};
    return {
      n: k + 1, type: "library", item_id: p.item_id, title: it.title ?? "", page: p.page || null,
      section: it.section ?? null, has_file: !!it.file_path, year: it.year ?? null,
    };
  });
  return { ok: true as const, g, answer: fixed.text, sources };
}

/// Citation offsets may be character or UTF-8 byte offsets; converts a byte
/// offset to a character index when needed.
function toChar(text: string, offset: number, bytes: boolean): number {
  if (!bytes) return Math.min(offset, text.length);
  const enc = new TextEncoder();
  let b = 0;
  for (let i = 0; i < text.length; i++) {
    if (b >= offset) return i;
    b += enc.encode(text[i]).length;
  }
  return text.length;
}

/// Puts [n] markers where Google Search backed the answer (moved to the end of
/// the word or sentence), and lists the web pages that were actually cited.
function webSources(text: string, cites: Citation[]) {
  const byteLen = new TextEncoder().encode(text).length;
  const bytes = byteLen !== text.length && cites.some((c) => c.end > text.length);
  const urls: string[] = [];
  const titles = new Map<string, string>();
  const marks = new Map<number, number[]>();
  for (const c of cites) {
    if (!c.url) continue;
    if (!urls.includes(c.url)) urls.push(c.url);
    if (c.title && !titles.get(c.url)) titles.set(c.url, c.title);
    let at = toChar(text, c.end, bytes);
    while (at < text.length && !/[\s.,;:!?)।]/.test(text[at])) at++;
    while (at < text.length && /[.!?।]/.test(text[at])) at++;
    const n = urls.indexOf(c.url) + 1;
    const list = marks.get(at) ?? [];
    if (!list.includes(n)) list.push(n);
    marks.set(at, list);
  }
  let out = text;
  for (const at of [...marks.keys()].sort((a, b) => b - a)) {
    const tag = marks.get(at)!.sort((a, b) => a - b).map((n) => `[${n}]`).join("");
    out = out.slice(0, at) + tag + out.slice(at);
  }
  const sources = urls.map((u, k) => {
    let host = "";
    try {
      host = new URL(u).hostname.replace(/^www\./, "");
    } catch (_) { /* keep empty */ }
    const t = titles.get(u) ?? "";
    return { n: k + 1, type: "web", title: t || host || u, url: u };
  });
  return { text: out.trim(), sources };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply({ error: "Method not allowed" }, 405);

  const body = await req.json().catch(() => ({}));
  let me: { id: string } | null = null;
  const testSecret = req.headers.get("x-push-secret");
  if (testSecret && body?.test_member_id) {
    // Server-side test (database only, with the Vault secret): ask as a member.
    const { data: ok } = await db.rpc("push_webhook_secret_matches", { p_secret: testSecret });
    if (ok !== true) return reply({ error: "Forbidden" }, 403);
    me = { id: String(body.test_member_id) };
  } else {
    const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const { data: auth } = await db.auth.getUser(jwt);
    if (!auth?.user) return reply({ error: "Sign in first." }, 401);
    const { data: m } = await db.from("members").select("id").eq("user_id", auth.user.id).maybeSingle();
    me = m;
  }
  if (!me) return reply({ error: "Only party members can use the study assistant." }, 403);

  const question = String(body?.question ?? "").trim().slice(0, 1000);
  if (question.length < 2) return reply({ error: "Write a question." }, 400);
  const lang: Lang = ["ml", "en"].includes(body?.language) ? body.language : "auto";
  const ml = lang === "ml" || (lang === "auto" && isMalayalam(question));

  // The chat this question belongs to, and its last turns.
  let chatId: string | null = typeof body?.chat_id === "string" && body.chat_id ? body.chat_id : null;
  let history: Turn[] = [];
  if (chatId) {
    const { data: chat } = await db.from("study_chats").select("id")
      .eq("id", chatId).eq("member_id", me.id).is("deleted_at", null).maybeSingle();
    if (!chat) return reply({ error: ml ? "ഈ ചാറ്റ് ഇപ്പോൾ ഇല്ല." : "This chat is no longer there." }, 404);
    const { data: turns } = await db.from("study_questions").select("question, answer, mode")
      .eq("chat_id", chatId).order("created_at", { ascending: false }).limit(3);
    history = (turns ?? []).reverse().map((t: any) => ({
      question: String(t.question ?? "").slice(0, 400),
      answer: ["library", "web", "ai"].includes(t.mode)
        ? String(t.answer ?? "").replace(/\[\d+\]/g, "").slice(0, 600)
        : "(no answer)",
    }));
  }

  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { count } = await db.from("study_questions").select("id", { count: "exact", head: true })
    .eq("member_id", me.id).gte("created_at", since);
  if ((count ?? 0) >= DAILY_LIMIT) {
    return reply({
      error: ml
        ? `ഇന്നത്തെ ${DAILY_LIMIT} ചോദ്യങ്ങളുടെ പരിധി കഴിഞ്ഞു. നാളെ വീണ്ടും ചോദിക്കൂ.`
        : `You have asked ${DAILY_LIMIT} questions today. Please ask again tomorrow.`,
    }, 429);
  }

  // The whole answer must be ready well inside the edge function's limit.
  const started = Date.now();
  const left = () => 110_000 - (Date.now() - started);
  let hitLimit = false;
  const note = (what: string, e: unknown) => {
    if (!(e instanceof GeminiError) || e.notSetUp) throw e;
    if (e.limited) hitLimit = true;
    console.error(what, e.message);
  };

  let mode: "library" | "web" | "ai" | "not_found" | "error" = "not_found";
  let answer = "";
  let sources: any[] = [];
  let queries: string[] = [];
  let tokensIn = 0, tokensOut = 0;
  let standalone = question;
  let title = "";
  lastBest = 0;
  lastSearch = "";
  try {
    const read = await readQuestion(question, history, !chatId);
    standalone = read.standalone;
    title = read.title;
    let passages: Passage[] = [];
    try {
      passages = await findPassages(read.search);
    } catch (e) {
      // Library search unavailable for now (for example the free tier's daily
      // embedding limit): carry on to the web and general-knowledge answers.
      note("library search failed", e);
    }
    if (passages.length && left() > 20_000) {
      try {
        const lib = await libraryAnswer(standalone, passages, lang, Math.min(45_000, left() - 15_000));
        tokensIn += lib.g.tokensIn;
        tokensOut += lib.g.tokensOut;
        if (lib.ok) {
          mode = "library";
          answer = lib.answer;
          sources = lib.sources;
        }
      } catch (e) {
        note("library answer failed", e);
      }
    }
    if (mode !== "library" && left() > 35_000) {
      try {
        const g = await generate({
          system: withLanguage(WEB_SYSTEM, lang), prompt: standalone, search: true,
          timeoutMs: Math.min(40_000, left() - 25_000),
        });
        tokensIn += g.tokensIn;
        tokensOut += g.tokensOut;
        queries = g.queries;
        const web = webSources(g.text, g.citations);
        // No web source, no answer: a web reply must always show where it came from.
        if (g.text && web.sources.length) {
          mode = "web";
          answer = web.text;
          sources = web.sources;
        }
      } catch (e) {
        // Web search refused (for example the free tier has no Google Search
        // quota): fall through to the general-knowledge answer.
        note("web search failed", e);
      }
    }
    if (mode !== "library" && mode !== "web" && left() > 10_000) {
      // Neither the library nor the web: answer from general knowledge, like
      // ChatGPT, clearly marked in the app as having no sources.
      try {
        const context = history.length
          ? "Conversation so far:\n" + history.map((t) => `Member: ${t.question}\nAssistant: ${t.answer}`).join("\n") + "\n\n"
          : "";
        const g = await generate({
          system: withLanguage(AI_SYSTEM, lang), prompt: `${context}Question: ${question}`,
          timeoutMs: Math.min(45_000, left() - 5_000),
        });
        tokensIn += g.tokensIn;
        tokensOut += g.tokensOut;
        if (g.text.trim()) {
          mode = "ai";
          answer = g.text.trim().replace(/\[\d+\]/g, "");
          sources = [];
        }
      } catch (e) {
        note("general answer failed", e);
      }
    }
    if (mode === "not_found" && hitLimit) {
      // Nothing answered because the AI service's daily allowance is used up:
      // say so plainly instead of "not found".
      mode = "error";
      answer = ml
        ? "പഠന സഹായിയുടെ ഇന്നത്തെ AI ഉപയോഗ പരിധി കഴിഞ്ഞു. കുറച്ച് മണിക്കൂറുകൾക്ക് ശേഷം വീണ്ടും ശ്രമിക്കൂ."
        : "The study assistant has reached today's AI usage limit. Please try again in a few hours.";
    }
  } catch (e) {
    console.error(e);
    mode = "error";
    const setup = e instanceof GeminiError && e.notSetUp;
    const busy = e instanceof GeminiError && (e.limited || e.busy);
    const limit = e instanceof GeminiError && e.limited;
    answer = limit
      ? (ml
        ? "പഠന സഹായിയുടെ ഇന്നത്തെ AI ഉപയോഗ പരിധി കഴിഞ്ഞു. കുറച്ച് മണിക്കൂറുകൾക്ക് ശേഷം വീണ്ടും ശ്രമിക്കൂ."
        : "The study assistant has reached today's AI usage limit. Please try again in a few hours.")
      : setup
      ? (ml ? "പഠന സഹായി ഇതുവരെ സജ്ജമാക്കിയിട്ടില്ല." : "The study assistant is not set up yet.")
      : busy
      ? (ml ? "ഇപ്പോൾ തിരക്കാണ്. അൽപം കഴിഞ്ഞ് വീണ്ടും ശ്രമിക്കൂ." : "The assistant is busy. Please try again in a minute.")
      : (ml ? "എന്തോ പിശക് സംഭവിച്ചു. വീണ്ടും ശ്രമിക്കൂ." : "Something went wrong. Please try again.");
  }

  const now = new Date().toISOString();
  if (!chatId) {
    const name = title || (question.length > 60 ? question.slice(0, 57).trimEnd() + "…" : question);
    const { data: chat, error } = await db.from("study_chats")
      .insert({ member_id: me.id, title: name, answer_language: lang }).select("id").single();
    if (error) console.error("chat insert", error.message);
    chatId = chat?.id ?? null;
    title = name;
  } else {
    await db.from("study_chats").update({ updated_at: now, answer_language: lang }).eq("id", chatId);
  }

  const { data: row } = await db.from("study_questions").insert({
    member_id: me.id, chat_id: chatId, answer_language: lang, question, mode, answer, sources, search_queries: queries,
    model: CHAT_MODEL, tokens_in: tokensIn, tokens_out: tokensOut, searches: queries.length,
    best_similarity: lastBest, search_text: lastSearch,
  }).select("id, created_at").single();

  return reply({
    id: row?.id, created_at: row?.created_at, chat_id: chatId, chat_title: title || undefined,
    mode, answer, sources, search_queries: queries,
  });
});
