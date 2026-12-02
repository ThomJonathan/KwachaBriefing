import { createClient } from "@supabase/supabase-js";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const CRON_SECRET = Deno.env.get("CRON_SECRET");

const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false },
});

function decodeEntities(str: string): string {
    return str
        .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
        .replace(/&#(\d+);/g, (_, code) => String.fromCharCode(Number(code)))
        .replace(/&#x([0-9a-fA-F]+);/g, (_, hex) =>
            String.fromCharCode(parseInt(hex, 16)),
        )
        .replace(/&quot;/g, '"')
        .replace(/&apos;/g, "'")
        .replace(/&lt;/g, "<")
        .replace(/&gt;/g, ">")
        .replace(/&amp;/g, "&");
}

function stripHtml(html: string | null | undefined): string | null {
    if (!html) return null;
    const cleaned = decodeEntities(html)
        .replace(/<[^>]+>/g, " ")
        .replace(/\s+/g, " ")
        .trim();
    return cleaned.length > 0 ? cleaned : null;
}

function extractTag(block: string, tagName: string): string | null {
    const regex = new RegExp(
        `<${tagName}(?:\\s[^>]*)?>([\\s\\S]*?)</${tagName}>`,
        "i",
    );
    const match = block.match(regex);
    return match ? decodeEntities(match[1]).trim() : null;
}

function extractAllTags(block: string, tagName: string): string[] {
    const regex = new RegExp(
        `<${tagName}(?:\\s[^>]*)?>([\\s\\S]*?)</${tagName}>`,
        "gi",
    );
    const results: string[] = [];
    let match: RegExpExecArray | null;
    while ((match = regex.exec(block)) !== null) {
        const val = stripHtml(match[1]);
        if (val) results.push(val);
    }
    return results;
}

function extractImageFromRss(itemXml: string): string | null {
    const mediaMatch = itemXml.match(
        /<(?:media:content|media:thumbnail|enclosure)[^>]*\burl=["']([^"']+)["']/i,
    );
    if (mediaMatch?.[1]) return mediaMatch[1].trim();

    const descMatch = itemXml.match(/<description[^>]*>([\s\S]*?)<\/description>/i);
    const desc = descMatch ? decodeEntities(descMatch[1]) : itemXml;
    const imgMatch = desc.match(/<img[^>]*\bsrc=["']([^"']+)["']/i);
    return imgMatch?.[1]?.trim() ?? null;
}

interface ParsedItem {
    url: string;
    title: string;
    summary: string | null;
    imageUrl: string | null;
    publishedAt: string | null;
    author: string | null;
    tags: string[];
}

function parseRssItems(xml: string): ParsedItem[] {
    const items: ParsedItem[] = [];
    const itemRegex = /<item\b[^>]*>([\s\S]*?)<\/item>/gi;
    let match: RegExpExecArray | null;

    while ((match = itemRegex.exec(xml)) !== null) {
        const block = match[1];
        const url = extractTag(block, "link");
        const title = stripHtml(extractTag(block, "title"));
        if (!url || !title) continue;

        const rawDesc =
            extractTag(block, "content:encoded") || extractTag(block, "description");
        const rawDate = extractTag(block, "pubDate") || extractTag(block, "dc:date");
        const parsedDate = rawDate ? new Date(rawDate) : null;
        const publishedAt =
            parsedDate && !Number.isNaN(parsedDate.getTime())
                ? parsedDate.toISOString()
                : null;

        const author =
            stripHtml(extractTag(block, "dc:creator")) ||
            stripHtml(extractTag(block, "author"));

        const tags = extractAllTags(block, "category");

        items.push({
            url,
            title,
            summary: stripHtml(rawDesc),
            imageUrl: extractImageFromRss(block),
            publishedAt,
            author,
            tags,
        });
    }
    return items;
}

function parseJsonItems(rawText: string): ParsedItem[] {
    const data = JSON.parse(rawText);
    const rows = Array.isArray(data)
        ? data
        : Array.isArray(data?.items)
            ? data.items
            : [];

    const parsed: ParsedItem[] = [];
    for (const row of rows) {
        const url = typeof row?.link === "string" ? row.link : row?.url;
        const title =
            typeof row?.title === "string"
                ? stripHtml(row.title)
                : stripHtml(row?.title?.rendered);
        if (!url || !title) continue;

        const summaryRaw =
            typeof row?.excerpt === "string"
                ? row.excerpt
                : row?.excerpt?.rendered ?? row?.summary ?? null;

        const dateRaw = row?.date_gmt
            ? `${row.date_gmt}Z`
            : row?.published_at ?? row?.date ?? null;
        const dt = dateRaw ? new Date(dateRaw) : null;
        const publishedAt =
            dt && !Number.isNaN(dt.getTime()) ? dt.toISOString() : null;

        const imageUrl =
            row?.jetpack_featured_media_url ?? row?.image_url ?? null;

        parsed.push({
            url,
            title,
            summary: stripHtml(summaryRaw),
            imageUrl,
            publishedAt,
            author: typeof row?.author === "string" ? row.author : null,
            tags: Array.isArray(row?.tags)
                ? row.tags.filter((t: unknown): t is string => typeof t === "string")
                : [],
        });
    }
    return parsed;
}

Deno.serve(async (req: Request) => {
    if (CRON_SECRET) {
        const provided = req.headers.get("x-cron-secret");
        if (provided !== CRON_SECRET) {
            return new Response(JSON.stringify({ error: "Unauthorized" }), {
                status: 401,
                headers: { "Content-Type": "application/json" },
            });
        }
    }

    const { data: feeds, error: feedsErr } = await supabase
        .from("feeds")
        .select("*")
        .eq("is_active", true);

    if (feedsErr) {
        return new Response(JSON.stringify({ error: feedsErr.message }), {
            status: 500,
            headers: { "Content-Type": "application/json" },
        });
    }

    const now = Date.now();
    const dueFeeds = (feeds ?? []).filter((f: {
        last_fetched_at?: string | null;
        fetch_interval_minutes?: number | null;
    }) => {
        if (!f.last_fetched_at) return true;
        const intervalMs = (f.fetch_interval_minutes ?? 30) * 60 * 1000;
        return now - new Date(f.last_fetched_at).getTime() >= intervalMs;
    });

    const summary = [];

    for (const feed of dueFeeds) {
        const startedAt = new Date().toISOString();
        let httpStatus: number | null = null;
        let itemsFound = 0;
        let itemsNew = 0;
        let errorMsg: string | null = null;

        try {
            const headers: Record<string, string> = {
                "User-Agent": "Mozilla/5.0 (compatible; MalawiNewsCollector/1.0)",
                Accept: "application/rss+xml, application/xml, text/xml, application/json",
            };
            if (feed.etag) headers["If-None-Match"] = feed.etag;
            if (feed.last_modified) headers["If-Modified-Since"] = feed.last_modified;

            const controller = new AbortController();
            const timer = setTimeout(() => controller.abort(), 15000);
            const res = await fetch(feed.url, {
                headers,
                signal: controller.signal,
            }).finally(() => clearTimeout(timer));

            httpStatus = res.status;

            if (res.status === 304) {
                await supabase
                    .from("feeds")
                    .update({
                        last_fetched_at: new Date().toISOString(),
                        consecutive_failures: 0,
                    })
                    .eq("id", feed.id);

                summary.push({ feed_id: feed.id, status: 304, found: 0, new: 0 });
                continue;
            }

            if (!res.ok) {
                throw new Error(`HTTP ${res.status}`);
            }

            const bodyText = await res.text();
            const parsedItems =
                feed.format === "json"
                    ? parseJsonItems(bodyText)
                    : parseRssItems(bodyText);

            itemsFound = parsedItems.length;

            for (const item of parsedItems) {
                const { data: rpcRows, error: rpcErr } = await supabase.rpc(
                    "ingest_article",
                    {
                        p_feed_id: feed.id,
                        p_url: item.url,
                        p_title: item.title,
                        p_summary: item.summary,
                        p_image_url: item.imageUrl,
                        p_published_at: item.publishedAt,
                        p_author: item.author,
                        p_tags: item.tags,
                    },
                );

                if (rpcErr) {
                    console.error(`ingest_article error on feed ${feed.id}:`, rpcErr.message);
                    continue;
                }
                const first = Array.isArray(rpcRows) ? rpcRows[0] : rpcRows;
                if (first?.out_is_new) {
                    itemsNew += 1;
                }
            }

            const nextEtag = res.headers.get("etag") ?? feed.etag;
            const nextLastMod = res.headers.get("last-modified") ?? feed.last_modified;
            const fetchedAt = new Date().toISOString();

            await supabase
                .from("feeds")
                .update({
                    etag: nextEtag,
                    last_modified: nextLastMod,
                    last_fetched_at: fetchedAt,
                    last_success_at: fetchedAt,
                    consecutive_failures: 0,
                })
                .eq("id", feed.id);
        } catch (err) {
            errorMsg = err instanceof Error ? err.message : String(err);
            await supabase
                .from("feeds")
                .update({
                    last_fetched_at: new Date().toISOString(),
                    consecutive_failures: (feed.consecutive_failures ?? 0) + 1,
                })
                .eq("id", feed.id);
        } finally {
            await supabase.from("fetch_logs").insert({
                feed_id: feed.id,
                started_at: startedAt,
                finished_at: new Date().toISOString(),
                http_status: httpStatus,
                items_found: itemsFound,
                items_new: itemsNew,
                error: errorMsg,
            });
        }

        summary.push({
            feed_id: feed.id,
            http_status: httpStatus,
            found: itemsFound,
            new: itemsNew,
            error: errorMsg,
        });
    }

    return new Response(
        JSON.stringify({ processed_feeds: dueFeeds.length, results: summary }),
        { status: 200, headers: { "Content-Type": "application/json" } },
    );
});