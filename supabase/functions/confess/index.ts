// Single write path for confessions: validates, filters, then inserts with the service role.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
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
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { data, error } = await sb.from("confessions").insert({ body: text }).select().single();
    if (error) throw error;
    return Response.json(data, { headers: cors });
  } catch (e) {
    return Response.json({ error: String(e?.message ?? e) }, { status: 500, headers: cors });
  }
});
