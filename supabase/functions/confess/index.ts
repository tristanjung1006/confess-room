// Single write path for confessions: validates, filters, then inserts with the service role.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  // Only our own page may call this from a browser.
  "Access-Control-Allow-Origin": "https://confess-room.vercel.app",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

// Public event screen: block slurs and doxxing patterns before anything hits the big screen.
const BLOCK = [
  /씨발|시발|ㅅㅂ|병신|ㅂㅅ|좆|존나|개새|미친놈|미친년|fuck|shit|bitch|cunt|nigg/i,
  /\d{2,3}-?\d{3,4}-?\d{4}/, // phone numbers
  /[\w.+-]+@[\w-]+\.[\w.]+/, // emails
  /https?:\/\//i,
];

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const { body } = await req.json();
    const text = String(body ?? "").trim().replace(/\s+/g, " ");
    if (text.length < 2 || text.length > 140) {
      return Response.json({ error: "Keep it between 2 and 140 characters." }, { status: 400, headers: cors });
    }
    if (BLOCK.some((r) => r.test(text))) {
      return Response.json({ error: "This one can't go on the big screen. Please drop slurs, contact info and links." }, { status: 422, headers: cors });
    }
    if (/<[^>]*>|&lt;|&gt;/i.test(text) || /[\u0000-\u001f\u200b-\u200f\u202a-\u202e]/.test(text)) {
      return Response.json({ error: "Plain text only, please." }, { status: 422, headers: cors });
    }
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    // The whole venue may share one IP, so this only stops scripted floods.
    const raw = (req.headers.get("x-forwarded-for") ?? "unknown").split(",")[0].trim();
    const { data: ip } = await sb.rpc("hash_ip", { raw });
    const since = new Date(Date.now() - 60_000).toISOString();
    const { count } = await sb.from("rate_events").select("*", { count: "exact", head: true })
      .eq("ip", ip).eq("kind", "confess").gte("at", since);
    if ((count ?? 0) >= 40) {
      return Response.json({ error: "Too many confessions right now. Try again in a minute." }, { status: 429, headers: cors });
    }

    // Same line in the last 30 minutes: point people at the existing one instead of a duplicate.
    const { data: dup } = await sb.from("confessions").select("id").ilike("body", text.replace(/[%_\\]/g, "\\$&"))
      .gte("created_at", new Date(Date.now() - 30 * 60_000).toISOString()).limit(1);
    if (dup && dup.length) {
      return Response.json({ error: "Someone already confessed that. Tap 🙋 on it instead!" }, { status: 409, headers: cors });
    }

    await sb.from("rate_events").insert({ ip, kind: "confess" });
    sb.rpc("purge_rate_events").then(() => {});
    const { data, error } = await sb.from("confessions").insert({ body: text }).select().single();
    if (error) throw error;
    return Response.json(data, { headers: cors });
  } catch (e) {
    console.error(e); // details stay in logs, not in the response
    return Response.json({ error: "Something went wrong. Try again." }, { status: 500, headers: cors });
  }
});
