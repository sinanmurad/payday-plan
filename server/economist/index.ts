// Saldovero ekonomisti: kapı. Aboneliği doğrular, günlük hakkı sayar, core.ts
// cevaplar. Soru, cevap ve rakamlar hiçbir yere kaydedilmez.
import { createClient } from "npm:@supabase/supabase-js@2.49.4";
import { advise, LANGS, type Said } from "./core.ts";
import { verifyPaid } from "./verify.ts";

const PER_DAY = 40; // bir abone, bir gün
const ALL_DAY = 4000; // herkes, bir gün: maliyet tavanı

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

const hash = async (s: string) =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)))]
    .map((x) => x.toString(16).padStart(2, "0")).join("");

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method" });
  const text = await req.text();
  if (text.length > 32000) return json(413, { error: "size" });
  let b: Record<string, unknown>;
  try {
    b = JSON.parse(text);
  } catch {
    return json(400, { error: "json" });
  }
  const paid = await verifyPaid(b?.jws, {
    bundleId: "com.saldovero.app",
    products: ["com.saldovero.app.monthly", "com.saldovero.app.yearly"],
  });
  if (!paid) return json(401, { error: "subscription" });

  const lang = String(b.lang);
  const question = typeof b.question === "string" ? b.question.trim() : "";
  const raw = b.facts;
  if (!(lang in LANGS) || !question || question.length > 300 ||
    typeof raw !== "object" || raw === null) {
    return json(400, { error: "input" });
  }
  if (JSON.stringify(raw).length > 14000) return json(413, { error: "size" });
  const past: Said[] = (Array.isArray(b.past) ? b.past : []).slice(-4)
    .filter((m) => typeof m?.text === "string" && typeof m?.mine === "boolean")
    .map((m) => ({ role: m.mine ? "user" : "assistant", content: m.text.slice(0, 500) }));

  const key = Deno.env.get("GROQ_API_KEY");
  if (!key) return json(503, { error: "off" });
  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const { data: allowed, error } = await db.rpc("take_turn", {
    p_who: await hash(`saldovero:${paid.id}`),
    p_mine: PER_DAY,
    p_all: ALL_DAY,
  });
  if (error) {
    console.error("take_turn", error.code);
    return json(503, { error: "busy" });
  }
  if (!allowed) return json(429, { error: "limit" });

  try {
    const r = await advise({ key, lang, question, raw, past });
    if (r.ok) return json(200, { answer: r.answer, actions: r.actions });
    return json(r.status, { error: r.status === 429 ? "busy" : "model" });
  } catch (e) {
    console.error("advise", (e as Error).name);
    return json(502, { error: "model" });
  }
});
