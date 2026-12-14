// study-embed: prepares approved Study Centre material for the study assistant.
// Each item is cut into passages (its own details, then each PDF page), every
// passage gets a Gemini embedding, and the passages go into study_chunks.
// Called by pg_cron every 10 minutes when something is waiting (Vault secret
// in x-push-secret). Works until its time budget runs out; the next run goes on.

import { createClient } from "npm:@supabase/supabase-js@2.58.0";
import { embed, generate, GeminiError, vec } from "./gemini.ts";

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

const SECTION: Record<string, string> = {
  books: "Books & Publications",
  news: "News & Media",
  research: "Research & Articles",
  learning: "Party Learning Documents",
  history: "History & Archives",
};

/// Cuts text into passages of about `size` characters, ending at a sentence
/// or word break, with a little overlap so a fact is not split in two.
export function split(text: string, size = 1400, overlap = 200): string[] {
  const t = text.replace(/\s+/g, " ").trim();
  if (t.length <= size) return t ? [t] : [];
  const out: string[] = [];
  let start = 0;
  while (start < t.length) {
    let end = Math.min(t.length, start + size);
    if (end < t.length) {
      const window = t.slice(start + Math.floor(size * 0.6), end);
      const stop = Math.max(window.lastIndexOf(". "), window.lastIndexOf("। "), window.lastIndexOf("? "));
      const space = window.lastIndexOf(" ");
      const cut = stop >= 0 ? stop + 1 : space;
      if (cut > 0) end = start + Math.floor(size * 0.6) + cut;
    }
    out.push(t.slice(start, end).trim());
    if (end >= t.length) break;
    start = Math.max(end - overlap, start + 1);
  }
  return out.filter((s) => s.length > 20);
}

function details(i: any): string {
  const m = i.meta ?? {};
  const lines = [
    `${SECTION[i.section] ?? i.section}${i.subtype ? ` · ${i.subtype}` : ""}: ${i.title}`,
    i.author ? `Written by: ${i.author}` : "",
    i.year ? `Year: ${i.year}` : "",
    i.event_date ? `Date: ${i.event_date}` : "",
    i.place ? `Place: ${i.place}` : "",
    m.born || m.died ? `Life: ${m.born ?? "?"}–${m.died ?? ""}` : "",
    Array.isArray(m.roles) && m.roles.length ? `Positions: ${m.roles.join("; ")}` : "",
    Array.isArray(m.milestones) && m.milestones.length
      ? `Life timeline: ${m.milestones.map((x: any) => `${x.year} ${x.label}`).join("; ")}`
      : "",
    Array.isArray(i.topics) && i.topics.length ? `Topics: ${i.topics.join(", ")}` : "",
    i.source ? `Source: ${i.source}` : "",
    i.description ?? "",
    i.body ?? "",
  ];
  return lines.filter(Boolean).join("\n");
}

/// Indexes one item, resuming where an earlier run stopped. Returns how many
/// passages the item has and whether it is complete; stops at `deadline`.
async function indexItem(item: any, deadline: number): Promise<{ passages: number; complete: boolean }> {
  const rows: { page: number; chunk_no: number; body: string }[] = [];
  split(details(item), 1800).forEach((b, n) => rows.push({ page: 0, chunk_no: n, body: b }));
  const { data: pages, error } = await db.from("study_pages").select("page, body")
    .eq("item_id", item.id).order("page");
  if (error) throw error;
  for (const p of pages ?? []) {
    split(p.body ?? "").forEach((b, n) => rows.push({ page: p.page, chunk_no: n, body: b }));
  }

  const { data: have, error: he } = await db.from("study_chunks").select("page, chunk_no, body")
    .eq("item_id", item.id).limit(20000);
  if (he) throw he;
  const key = (r: { page: number; chunk_no: number }) => `${r.page}:${r.chunk_no}`;
  const done = new Map((have ?? []).map((h: any) => [key(h), h.body as string]));
  const wanted = new Set(rows.map(key));
  // Passages that no longer exist (or whose text changed) are replaced.
  const stale = (have ?? []).filter((h: any) => !wanted.has(key(h)) ||
    rows.find((r) => key(r) === key(h))?.body !== h.body);
  for (const h of stale) {
    await db.from("study_chunks").delete().eq("item_id", item.id).eq("page", h.page).eq("chunk_no", h.chunk_no);
    done.delete(key(h));
  }
  const todo = rows.filter((r) => !done.has(key(r)));

  for (let k = 0; k < todo.length; k += 45) {
    if (Date.now() > deadline) return { passages: rows.length, complete: false };
    const part = todo.slice(k, k + 45);
    const titles = part.map((r) => (r.page ? `${item.title} — page ${r.page}` : item.title));
    const vectors = await embed(part.map((r) => r.body), "doc", titles);
    const { error: e } = await db.from("study_chunks").upsert(
      part.map((r, j) => ({ item_id: item.id, ...r, embedding: vec(vectors[j]) })),
      { onConflict: "item_id,page,chunk_no" },
    );
    if (e) throw e;
  }
  const { error: u } = await db.from("study_items").update({ ai_indexed_at: new Date().toISOString() }).eq("id", item.id);
  if (u) throw u;
  return { passages: rows.length, complete: true };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const { data: ok } = await db.rpc("push_webhook_secret_matches", { p_secret: req.headers.get("x-push-secret") ?? "" });
  if (ok !== true) return new Response("Forbidden", { status: 403 });

  // Test mode for the developer: one model call, raw reply returned.
  const body = await req.json().catch(() => ({}));
  if (body?.diag) {
    try {
      if (body.diag === "embed") {
        const v = await embed([String(body.prompt ?? "test")], "query");
        return Response.json({ dims: v[0].length, head: v[0].slice(0, 4) });
      }
      const g = await generate({
        system: String(body.system ?? "Answer briefly."),
        prompt: String(body.prompt ?? "Say hello."),
        search: !!body.search,
        json: body.json ?? undefined,
        model: body.model ?? undefined,
      });
      return Response.json({ text: g.text, citations: g.citations, queries: g.queries, tokensIn: g.tokensIn, tokensOut: g.tokensOut, raw: body.raw ? g.raw : undefined });
    } catch (e) {
      return Response.json({ error: e instanceof Error ? e.message : String(e) }, { status: 500 });
    }
  }

  // Reply at once and index in the background, so the database's web-request
  // queue (which also sends push notifications) is not held up.
  // deno-lint-ignore no-explicit-any
  const runtime = (globalThis as any).EdgeRuntime;
  if (runtime?.waitUntil) {
    runtime.waitUntil(indexBatch().catch((e) => console.error(e)));
    return Response.json({ started: true }, { status: 202 });
  }
  return Response.json(await indexBatch());
});

async function indexBatch() {
  const deadline = Date.now() + 100_000;
  const done: { title: string; passages?: number; complete?: boolean; error?: string }[] = [];
  while (Date.now() < deadline) {
    const { data: todo, error } = await db.rpc("study_ai_todo", { p_limit: 5 });
    if (error) return { error: error.message, done };
    if (!todo?.length) break;
    let progressed = false;
    for (const item of todo) {
      if (Date.now() > deadline) break;
      try {
        const r = await indexItem(item, deadline);
        done.push({ title: item.title, ...r });
        progressed = r.complete;
        if (!r.complete) break;
      } catch (e) {
        const msg = e instanceof Error ? e.message : String(e);
        done.push({ title: item.title, error: msg });
        // No key, or Google asks us to slow down: stop and let the next run continue.
        if (e instanceof GeminiError && (e.notSetUp || e.limited || e.busy)) {
          console.log(JSON.stringify(done));
          return { stopped: msg, done };
        }
        // Any other failure: mark it so one bad item cannot block the queue.
        // A change to the item (or new PDF text) queues it again.
        await db.from("study_items").update({ ai_indexed_at: new Date().toISOString() }).eq("id", item.id);
      }
    }
    if (!progressed) break;
  }
  console.log(JSON.stringify(done));
  return { done };
}
