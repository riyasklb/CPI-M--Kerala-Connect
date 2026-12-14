// study-news: brings the party's own news into the Study Centre's News & Media
// section. Called every hour by the database (pg_cron), never by the app.
// For each active row in news_sources it reads the feed (RSS 2.0 or Atom,
// which covers YouTube channel feeds), and adds new items to study_items as
// approved News: headline, short summary, date and the link to the original.
// The call must carry the database's Vault secret in x-push-secret.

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

type Source = { id: string; name: string; kind: string; feed_url: string };
type Entry = { id: string; title: string; link: string; summary: string; published: string | null; thumb: string | null };

function decode(s: string): string {
  return s
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'").replace(/&#(\d+);/g, (_, n) => String.fromCharCode(Number(n)))
    .replace(/&amp;/g, "&");
}

function text(s: string): string {
  return decode(s).replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
}

function tag(block: string, name: string): string | null {
  const m = block.match(new RegExp(`<${name}(?:\\s[^>]*)?>([\\s\\S]*?)</${name}>`, "i"));
  return m ? m[1] : null;
}

function attr(block: string, name: string, attribute: string): string | null {
  const m = block.match(new RegExp(`<${name}[^>]*\\s${attribute}="([^"]+)"`, "i"));
  return m ? decode(m[1]) : null;
}

/** Channel descriptions end with subscribe and social-media links: keep the words before them. */
function cleanSummary(s: string): string {
  return s.split(/https?:\/\/|For more videos|Subscribe to|Follow (?:the|us)|▶/i)[0].trim();
}

function parse(xml: string, youtube: boolean): Entry[] {
  const out: Entry[] = [];
  const atom = /<entry[\s>]/i.test(xml);
  const blocks = xml.match(atom ? /<entry[\s>][\s\S]*?<\/entry>/gi : /<item[\s>][\s\S]*?<\/item>/gi) ?? [];
  for (const b of blocks.slice(0, 25)) {
    const title = text(tag(b, "title") ?? "");
    let link = atom ? (attr(b, "link", "href") ?? "") : text(tag(b, "link") ?? "");
    if (link.startsWith("http://")) link = "https://" + link.slice(7);
    const id = text(tag(b, "yt:videoId") ?? tag(b, "guid") ?? tag(b, "id") ?? link);
    let summary = text(tag(b, "media:description") ?? tag(b, "description") ?? tag(b, "summary") ?? tag(b, "content") ?? "");
    if (youtube) summary = cleanSummary(summary);
    const published = text(tag(b, "published") ?? tag(b, "pubDate") ?? tag(b, "updated") ?? tag(b, "dc:date") ?? "") || null;
    const thumb = attr(b, "media:thumbnail", "url") ?? attr(b, "enclosure", "url");
    if (!title || !link.startsWith("https://") || !id) continue;
    out.push({ id: id.slice(0, 300), title: title.slice(0, 300), link, summary: summary.slice(0, 600), published, thumb });
  }
  return out;
}

async function runSource(s: Source) {
  try {
    const res = await fetch(s.feed_url, { headers: { "User-Agent": "CPIM-Kerala-Connect/1.0 (+study centre)" } });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const entries = parse(await res.text(), s.kind === "youtube");
    if (entries.length === 0) throw new Error("No items found in the feed");
    const rows = entries.map((e) => {
      const when = e.published ? new Date(e.published) : null;
      return {
        unit_id: "state",
        section: "news",
        kind: s.kind === "youtube" ? "video" : "link",
        subtype: s.kind,
        title: e.title,
        description: e.summary,
        author: s.name,
        source: s.name,
        language: "ml",
        link_url: e.link,
        status: "approved",
        news_source_id: s.id,
        external_id: e.id,
        published_at: when && !isNaN(when.getTime()) ? when.toISOString() : new Date().toISOString(),
        meta: e.thumb ? { thumb: e.thumb } : {},
      };
    });
    const { error, count } = await db
      .from("study_items")
      .upsert(rows, { onConflict: "news_source_id,external_id", ignoreDuplicates: true, count: "exact" });
    if (error) throw new Error(error.message);
    await db.from("news_sources").update({ last_fetched_at: new Date().toISOString(), last_error: null }).eq("id", s.id);
    return { source: s.name, found: entries.length, added: count ?? 0 };
  } catch (e) {
    await db.from("news_sources").update({ last_fetched_at: new Date().toISOString(), last_error: String(e).slice(0, 300) }).eq("id", s.id);
    return { source: s.name, error: String(e) };
  }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = req.headers.get("x-push-secret") ?? "";
  const { data: ok } = await db.rpc("push_webhook_secret_matches", { p_secret: secret });
  if (ok !== true) return new Response("Forbidden", { status: 403 });

  const { data: sources, error } = await db.from("news_sources").select("id, name, kind, feed_url").eq("active", true);
  if (error) return Response.json({ error: error.message }, { status: 500 });
  const results = [];
  for (const s of (sources ?? []) as Source[]) results.push(await runSource(s));
  console.log(JSON.stringify(results));
  return Response.json(results);
});
