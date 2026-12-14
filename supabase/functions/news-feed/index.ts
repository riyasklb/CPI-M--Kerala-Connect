// news-feed: fills the Study Centre's News & Media screen.
// Called every 15 minutes by the database (pg_cron), never by the app; the
// call must carry the Vault secret in x-push-secret.
//
// For each active row in news_channels:
//  1. finds the YouTube channel from its handle (once), checking its name,
//     and keeps the channel's picture as the logo;
//  2. reads the channel's YouTube feed (latest 15 videos, no API key);
//  3. checks whether the channel is live now, and keeps the live video;
//  4. reads the website's RSS feed for articles, trying the candidate
//     addresses once and keeping the one that works.
// Items go into news_feed_items only. Mainstream channels never enter
// study_items, so they stay out of the library, its search and the assistant.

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

type Channel = {
  id: string;
  name: string;
  youtube_channel_id: string | null;
  youtube_handles: string[];
  expect_name: string;
  website_feed_url: string | null;
  feed_candidates: string[];
  logo_url: string | null;
};

const BROWSER = {
  "User-Agent":
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36",
  "Accept-Language": "en-IN,en;q=0.9,ml;q=0.8",
  "Cookie": "CONSENT=YES+1; SOCS=CAI",
};

async function get(url: string, ms = 12000): Promise<Response> {
  const ctrl = new AbortController();
  const t = setTimeout(() => ctrl.abort(), ms);
  try {
    return await fetch(url, { headers: BROWSER, signal: ctrl.signal, redirect: "follow" });
  } finally {
    clearTimeout(t);
  }
}

// ---------------------------------------------------------------- XML helpers

function decode(s: string): string {
  return s
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&");
}

function text(s: string): string {
  return decode(decode(s)).replace(/<[^>]+>/g, " ").replace(/\s+/g, " ").trim();
}

function tag(block: string, name: string): string | null {
  const m = block.match(new RegExp(`<${name}(?:\\s[^>]*)?>([\\s\\S]*?)</${name}>`, "i"));
  return m ? m[1] : null;
}

function attr(block: string, name: string, attribute: string): string | null {
  const m = block.match(new RegExp(`<${name}[^>]*\\s${attribute}="([^"]+)"`, "i"));
  return m ? decode(m[1]) : null;
}

function meta(html: string, key: string): string | null {
  const m = html.match(new RegExp(`<meta[^>]+(?:property|name|itemprop)="${key}"[^>]+content="([^"]*)"`, "i")) ??
    html.match(new RegExp(`<meta[^>]+content="([^"]*)"[^>]+(?:property|name|itemprop)="${key}"`, "i"));
  return m ? decode(m[1]) : null;
}

function when(s: string | null): string {
  const d = s ? new Date(s) : null;
  return d && !isNaN(d.getTime()) ? d.toISOString() : new Date().toISOString();
}

// ---------------------------------------------------------------- YouTube

/** The channel id, title and picture from a handle page; null if it does not match the expected name. */
async function resolveHandle(handle: string, expect: string) {
  const res = await get(`https://www.youtube.com/@${encodeURIComponent(handle)}`);
  if (!res.ok) return null;
  const html = await res.text();
  const id = html.match(/"externalId":"(UC[\w-]{22})"/)?.[1] ??
    html.match(/<meta itemprop="identifier" content="(UC[\w-]{22})"/)?.[1] ??
    html.match(/youtube\.com\/channel\/(UC[\w-]{22})/)?.[1];
  const title = meta(html, "og:title") ?? "";
  if (!id) return null;
  if (expect && !title.toLowerCase().includes(expect.toLowerCase())) return null;
  return { id, title, logo: meta(html, "og:image") };
}

async function channelLogo(channelId: string): Promise<string | null> {
  const res = await get(`https://www.youtube.com/channel/${channelId}`);
  if (!res.ok) return null;
  return meta(await res.text(), "og:image");
}

async function videos(ch: Channel, channelId: string) {
  const res = await get(`https://www.youtube.com/feeds/videos.xml?channel_id=${channelId}`);
  if (!res.ok) throw new Error(`YouTube feed HTTP ${res.status}`);
  const xml = await res.text();
  const rows = [];
  for (const b of xml.match(/<entry[\s>][\s\S]*?<\/entry>/gi) ?? []) {
    const vid = text(tag(b, "yt:videoId") ?? "");
    const title = text(tag(b, "title") ?? "");
    if (!vid || !title) continue;
    const desc = text(tag(b, "media:description") ?? "")
      .split(/https?:\/\/|For more videos|Subscribe to|Follow (?:the|us)|▶|#\w/i)[0].trim();
    rows.push({
      channel_id: ch.id,
      kind: "video",
      external_id: `yt:${vid}`,
      title: title.slice(0, 300),
      summary: desc.slice(0, 400),
      url: `https://www.youtube.com/watch?v=${vid}`,
      image_url: `https://i.ytimg.com/vi/${vid}/hqdefault.jpg`,
      video_id: vid,
      published_at: when(text(tag(b, "published") ?? "")),
    });
  }
  return rows;
}

/** A video id from YouTube's entity key: base64url of 0x12, 0x0b and the 11-character id. */
function idFromEntityKey(key: string): string | null {
  try {
    const b64 = key.replace(/-/g, "+").replace(/_/g, "/").replace(/%3D/g, "=");
    const bytes = atob(b64 + "===".slice((b64.length + 3) % 4));
    const id = bytes.slice(2, 13);
    return /^[\w-]{11}$/.test(id) ? id : null;
  } catch (_) {
    return null;
  }
}

/**
 * The live video id and title when the channel is live now, otherwise null.
 * A live channel's /live address serves the live video's watch page: its
 * view count says "watching now" with "isLive":true. An offline channel
 * serves its home page instead.
 */
async function live(channelId: string): Promise<{ id: string; title: string } | null> {
  const res = await get(`https://www.youtube.com/channel/${channelId}/live`);
  if (!res.ok) return null;
  const html = await res.text();
  const at = html.indexOf('"videoPrimaryInfoRenderer"');
  if (at < 0) return null;
  const info = html.slice(at, at + 5000);
  if (!/"isLive":true/.test(info)) return null;
  const id = html.match(/"currentVideoEndpoint":\{[\s\S]{0,600}?"videoId":"([\w-]{11})"/)?.[1] ??
    idFromEntityKey(info.match(/"isLive":true,[\s\S]{0,200}?"entityKey":"([^"]+)"/)?.[1] ?? "") ??
    html.match(/"videoDetails":\{"videoId":"([\w-]{11})"/)?.[1] ??
    meta(html, "og:url")?.match(/[?&]v=([\w-]{11})/)?.[1] ?? null;
  if (!id) return null;
  let title = "";
  const t = info.match(/"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)*)"/);
  if (t) {
    try { title = JSON.parse(`"${t[1]}"`); } catch (_) { title = t[1]; }
  }
  return { id, title: title.slice(0, 300) };
}

// ---------------------------------------------------------------- articles

function articleImage(b: string): string | null {
  const direct = attr(b, "media:content", "url") ?? attr(b, "media:thumbnail", "url") ??
    (/(image|jpe?g|png|webp)/i.test(attr(b, "enclosure", "type") ?? "jpg") ? attr(b, "enclosure", "url") : null);
  if (direct) return direct;
  const body = decode(tag(b, "content:encoded") ?? tag(b, "description") ?? "");
  return body.match(/<img[^>]+src="([^"]+)"/i)?.[1] ?? null;
}

async function articles(ch: Channel, feedUrl: string) {
  const res = await get(feedUrl);
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const xml = await res.text();
  const atom = /<entry[\s>]/i.test(xml) && !/<item[\s>]/i.test(xml);
  const blocks = xml.match(atom ? /<entry[\s>][\s\S]*?<\/entry>/gi : /<item[\s>][\s\S]*?<\/item>/gi) ?? [];
  const rows = [];
  for (const b of blocks.slice(0, 25)) {
    const title = text(tag(b, "title") ?? "");
    let link = atom ? (attr(b, "link", "href") ?? "") : text(tag(b, "link") ?? "");
    if (link.startsWith("http://")) link = "https://" + link.slice(7);
    if (!title || !link.startsWith("https://")) continue;
    const id = text(tag(b, "guid") ?? tag(b, "id") ?? link);
    let image = articleImage(b);
    if (image?.startsWith("http://")) image = "https://" + image.slice(7);
    rows.push({
      channel_id: ch.id,
      kind: "article",
      external_id: `a:${id}`.slice(0, 300),
      title: title.slice(0, 300),
      summary: text(tag(b, "description") ?? tag(b, "summary") ?? "").slice(0, 400),
      url: link,
      image_url: image && image.startsWith("https://") ? image : null,
      video_id: null,
      published_at: when(text(tag(b, "pubDate") ?? tag(b, "published") ?? tag(b, "updated") ?? tag(b, "dc:date") ?? "")),
    });
  }
  if (rows.length === 0) throw new Error("no items");
  return rows;
}

// ---------------------------------------------------------------- one channel

async function runChannel(ch: Channel) {
  const out: Record<string, unknown> = { channel: ch.id };
  const update: Record<string, unknown> = { last_fetched_at: new Date().toISOString() };
  const errors: string[] = [];
  let rows: Record<string, unknown>[] = [];

  // 1. YouTube channel
  let ytId = ch.youtube_channel_id;
  if (!ytId) {
    for (const h of ch.youtube_handles) {
      try {
        const r = await resolveHandle(h, ch.expect_name);
        if (r) {
          ytId = r.id;
          update.youtube_channel_id = r.id;
          if (r.logo) update.logo_url = r.logo;
          out.resolved = `${h} → ${r.id} (${r.title})`;
          break;
        }
      } catch (e) { errors.push(`@${h}: ${e}`); }
    }
    if (!ytId) errors.push("YouTube channel not found from its handles");
  } else if (!ch.logo_url) {
    try {
      const logo = await channelLogo(ytId);
      if (logo) update.logo_url = logo;
    } catch (e) { errors.push(`logo: ${e}`); }
  }

  // 2 + 3. Videos and live
  if (ytId) {
    const [v, l] = await Promise.allSettled([videos(ch, ytId), live(ytId)]);
    if (v.status === "fulfilled") { rows = rows.concat(v.value); out.videos = v.value.length; }
    else errors.push(`videos: ${v.reason}`);
    if (l.status === "fulfilled") {
      update.live_video_id = l.value?.id ?? null;
      update.live_title = l.value?.title ?? null;
      update.live_checked_at = new Date().toISOString();
      out.live = l.value?.id ?? false;
    } else errors.push(`live: ${l.reason}`);
  }

  // 4. Articles
  const tries = ch.website_feed_url ? [ch.website_feed_url] : ch.feed_candidates;
  for (const url of tries) {
    try {
      const a = await articles(ch, url);
      rows = rows.concat(a);
      out.articles = a.length;
      if (url !== ch.website_feed_url) update.website_feed_url = url;
      break;
    } catch (e) {
      if (ch.website_feed_url) errors.push(`articles: ${e}`);
    }
  }
  if (tries.length && out.articles === undefined && !ch.website_feed_url) out.articles = "no feed found";

  // A feed can list the same item twice; one upsert cannot touch a row twice.
  rows = [...new Map(rows.map((r) => [r.external_id as string, r])).values()];
  if (rows.length) {
    // Video titles and pictures change after upload (premieres, live replays): keep them fresh.
    const { error } = await db.from("news_feed_items").upsert(rows, { onConflict: "channel_id,external_id" });
    if (error) errors.push(`save: ${error.message}`);
  }
  update.last_error = errors.length ? errors.join(" | ").slice(0, 500) : null;
  await db.from("news_channels").update(update).eq("id", ch.id);
  if (errors.length) out.errors = errors;
  return out;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = req.headers.get("x-push-secret") ?? "";
  const { data: ok } = await db.rpc("push_webhook_secret_matches", { p_secret: secret });
  if (ok !== true) return new Response("Forbidden", { status: 403 });

  const { data, error } = await db
    .from("news_channels")
    .select("id, name, youtube_channel_id, youtube_handles, expect_name, website_feed_url, feed_candidates, logo_url")
    .eq("active", true)
    .order("sort_order");
  if (error) return Response.json({ error: error.message }, { status: 500 });

  const results = await Promise.all(((data ?? []) as Channel[]).map((c) => runChannel(c).catch((e) => ({ channel: c.id, error: String(e) }))));

  // Each channel keeps its newest 30 videos and 30 articles (and nothing over 45 days old).
  await db.rpc("prune_news_feed");

  console.log(JSON.stringify(results));
  return Response.json(results);
});
