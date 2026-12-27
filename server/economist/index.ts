// deno-lint-ignore-file no-explicit-any
// Saldovero ekonomisti: kapı. Aboneliği doğrular, günlük hakkı sayar, core.ts
// cevaplar. Soru, cevap ve rakamlar hiçbir yere kaydedilmez.
import { createClient } from "npm:@supabase/supabase-js@2.49.4";
import { advise, LANGS, type Said } from "./core.ts";
import { verifyPaid } from "./verify.ts";

// Bir abonenin günlük ve 30 günlük hakkı. Fiyatı düşük ülkede hak da az:
// maliyet geliri aşmasın. TestFlight denemesinde ülke boştur.
const LIMITS: Record<string, [number, number]> = {
  "": [40, 1000], TUR: [10, 100], BRA: [20, 200], MEX: [20, 200],
};
const USUAL: [number, number] = [30, 300];
const ALL_DAY = 1000; // herkes, bir gün: maliyet tavanı

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

const hash = async (s: string) =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)))]
    .map((x) => x.toString(16).padStart(2, "0")).join("");

/** Deneme kapısı: uydurma bütçelerle gerçek modeli sınar. Yalnızca veritabanı
 * yöneticisinin `lab` tablosuna yazdığı tek kullanımlık jetonla açılır. */
async function lab(b: any) {
  if (typeof b.lab !== "string" || b.lab.length < 32) return json(401, { error: "lab" });
  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const { data } = await db.from("lab").delete().eq("token", b.lab).select();
  if (!data?.length) return json(401, { error: "lab" });
  const out = [];
  const end = Date.now() + 110000;
  for (const c of b.cases) {
    const from = Date.now();
    const r = await advise({ key: Deno.env.get("GROQ_API_KEY")!, lang: c.lang ?? "tr", question: c.q, raw: { ...b.raw, ...c.raw }, past: c.past ?? [], linked: c.linked });
    out.push([c.q, r.ok ? r.answer : r.status, r.ok ? [r.math, ...r.actions] : [], Date.now() - from, r.trace]);
    if (Date.now() > end) break;
  }
  return json(200, out);
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method" });
  const text = await req.text();
  if (text.length > 64000) return json(413, { error: "size" });
  let b: Record<string, unknown>;
  try {
    b = JSON.parse(text);
  } catch {
    return json(400, { error: "json" });
  }
  if (b?.lab) return await lab(b);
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
  // Önceki mesajlar; "from" taşıyanlar kişinin bağladığı başka sohbetlerdendir.
  const said = (Array.isArray(b.past) ? b.past : []).slice(-40)
    .filter((m) => typeof m?.text === "string" && typeof m?.mine === "boolean");
  const past: Said[] = said.filter((m) => !m.from).slice(-16)
    .map((m) => ({ role: m.mine ? "user" : "assistant", content: m.text.slice(0, 900) }));
  const linked = said.filter((m) => typeof m.from === "string").slice(-24)
    .map((m) => `${m.from.slice(0, 10)} ${m.mine ? "person" : "you"}: ${m.text.slice(0, 600)}`);

  const key = Deno.env.get("GROQ_API_KEY");
  if (!key) return json(503, { error: "off" });
  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const [day, month] = LIMITS[paid.country] ?? USUAL;
  const { data: turn, error } = await db.rpc("take_turn", {
    p_who: await hash(`saldovero:${paid.id}`),
    p_mine: day,
    p_month: month,
    p_all: ALL_DAY,
  });
  if (error) {
    console.error("take_turn", error.code);
    return json(503, { error: "busy" });
  }
  if (turn === "all") return json(503, { error: "busy" });
  if (turn !== "ok") return json(429, { error: "limit", month: turn === "month" });

  try {
    const r = await advise({ key, lang, question, raw, past, linked });
    if (r.ok) {
      // Eski uygulama yeni günlük gideri "ödeme ekle" olarak tanır.
      const actions = b.v === 2 ? r.actions : r.actions.map((x: any) =>
        x?.kind === "addLiving" ? { ...x, kind: "addBill" } : x);
      return json(200, { answer: r.answer, actions, math: r.math });
    }
    return json(r.status, { error: r.status === 429 ? "busy" : "model" });
  } catch (e) {
    console.error("advise", (e as Error).name);
    return json(502, { error: "model" });
  }
});
