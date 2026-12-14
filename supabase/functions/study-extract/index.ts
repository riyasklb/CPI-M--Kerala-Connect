// study-extract: reads the text inside a Study Centre PDF, page by page, so
// members can search inside books. Called by the database when a PDF is
// added or replaced (never by the app), with { "item_id": "..." } and the
// Vault secret in x-push-secret. Saves each page's text to study_pages and
// the real page count to study_items. Scanned books and PDFs in old
// Malayalam fonts have no usable text: those need OCR (planned later).

import { createClient } from "npm:@supabase/supabase-js@2.58.0";
import { extractText, getDocumentProxy } from "npm:unpdf@0.12.1";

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

const MAX_PAGES = 800;

/** Text with real letters (not the junk old Malayalam fonts produce). */
function usable(t: string): boolean {
  const letters = (t.match(/[ഀ-ൿa-zA-Z]/g) ?? []).length;
  return letters >= 20;
}

async function extract(itemId: string) {
  const { data: item } = await db.from("study_items").select("id, file_path, kind").eq("id", itemId).maybeSingle();
  if (!item?.file_path) return { item: itemId, skipped: "no file" };

  const { data: file, error } = await db.storage.from("study-files").download(item.file_path);
  if (error || !file) throw new Error(`download: ${error?.message}`);
  const pdf = await getDocumentProxy(new Uint8Array(await file.arrayBuffer()));
  const { totalPages, text } = await extractText(pdf, { mergePages: false });
  const pages = (text as string[]).slice(0, MAX_PAGES);

  await db.from("study_pages").delete().eq("item_id", itemId);
  const rows = pages
    .map((t, i) => ({ item_id: itemId, page: i + 1, body: t.replace(/\s+/g, " ").trim().slice(0, 20000) }))
    .filter((r) => usable(r.body));
  for (let i = 0; i < rows.length; i += 50) {
    const { error: e } = await db.from("study_pages").insert(rows.slice(i, i + 50));
    if (e) throw new Error(`save pages: ${e.message}`);
  }
  await db.from("study_items").update({ page_count: totalPages }).eq("id", itemId);
  return { item: itemId, pages: totalPages, withText: rows.length };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = req.headers.get("x-push-secret") ?? "";
  const { data: ok } = await db.rpc("push_webhook_secret_matches", { p_secret: secret });
  if (ok !== true) return new Response("Forbidden", { status: 403 });
  try {
    const body = await req.json();
    const ids: string[] = Array.isArray(body?.item_ids) ? body.item_ids : body?.item_id ? [body.item_id] : [];
    const results = [];
    for (const id of ids.slice(0, 5)) results.push(await extract(id));
    console.log(JSON.stringify(results));
    return Response.json(results);
  } catch (e) {
    console.error("study-extract failed", e);
    return Response.json({ error: String(e) }, { status: 500 });
  }
});
