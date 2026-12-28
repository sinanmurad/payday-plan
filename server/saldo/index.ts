// deno-lint-ignore-file no-explicit-any
// Saldovero ekonomisti: kapı. Aboneliği doğrular, günlük hakkı sayar; mind.ts
// anlar ve yazar. Soru, cevap ve rakamlar hiçbir yere kaydedilmez.
import { createClient } from "npm:@supabase/supabase-js@2.49.4";
import { type Said, understand, type Values, write } from "./mind.ts";
import { verifyPaid } from "./verify.ts";
import { LANGS } from "./words.ts";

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

const admin = () => createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false } },
);

/** İkinci adım aynı sorunun devamıdır, ayrıca sayılmaz: kısa ömürlü mühür. */
async function seal(who: string, question: string, minute: number) {
  const key = await crypto.subtle.importKey("raw",
    new TextEncoder().encode(Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!),
    { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const b = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`saldo|${who}|${minute}|${question}`));
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
}

/** Deneme kapısı: uydurma bütçelerle gerçek modeli sınar. Yalnızca veritabanı
 * yöneticisinin `lab` tablosuna yazdığı tek kullanımlık jetonla açılır. */
async function lab(b: any) {
  if (typeof b.lab !== "string" || b.lab.length < 32) return json(401, { error: "lab" });
  const { data } = await admin().from("lab").delete().eq("token", b.lab).select();
  if (!data?.length) return json(401, { error: "lab" });
  const key = Deno.env.get("GROQ_API_KEY")!;
  const out = [];
  const end = Date.now() + 110000;
  for (const c of b.cases) {
    if (Date.now() > end) break;
    const from = Date.now();
    const trace: any = {};
    const r = c.records
      ? await understand({ key, question: c.q, records: c.records, past: c.past ?? [], trace })
      : await write({ key, lang: c.lang ?? "tr", question: c.q, values: { ...b.values, ...c.values }, findings: c.findings ?? b.findings,
        results: c.results ?? [], past: c.past ?? [], home: c.home, trace });
    out.push([c.q, r, Date.now() - from, trace]);
  }
  return json(200, out);
}

const texts = (v: unknown, n: number, size: number): string[] =>
  Array.isArray(v) ? v.filter((x) => typeof x === "string").slice(0, n).map((x) => x.slice(0, size)) : [];

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method" });
  const text = await req.text();
  if (text.length > 64000) return json(413, { error: "size" });
  let b: any;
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
  if (!(lang in LANGS) || !question || question.length > 300 || (b.step !== 1 && b.step !== 2)) {
    return json(400, { error: "input" });
  }
  const values: Values = {};
  if (b.step === 1) {
    if (typeof b.records !== "object" || b.records === null) return json(400, { error: "input" });
    if (JSON.stringify(b.records).length > 14000) return json(413, { error: "size" });
  } else {
    for (const [k, v] of Object.entries(b.values ?? {}).slice(0, 120)) {
      if (/^[a-z][a-z0-9_]{0,30}$/.test(k) && Array.isArray(v) && typeof v[0] === "string" && typeof v[1] === "string") {
        values[k] = [v[0].slice(0, 40), v[1].slice(0, 200)];
      }
    }
    if (!Object.keys(values).length) return json(400, { error: "input" });
  }
  // Önceki mesajlar; "from" taşıyanlar kişinin bağladığı başka sohbetlerdendir.
  const said = (Array.isArray(b.past) ? b.past : []).slice(-40)
    .filter((m: any) => typeof m?.text === "string" && typeof m?.mine === "boolean");
  const past: Said[] = said.filter((m: any) => !m.from).slice(-12)
    .map((m: any) => ({ role: m.mine ? "user" : "assistant", content: m.text.slice(0, 900) }));
  const linked = said.filter((m: any) => typeof m.from === "string").slice(-24)
    .map((m: any) => `${m.from.slice(0, 10)} ${m.mine ? "person" : "app"}: ${m.text.slice(0, 600)}`);

  const key = Deno.env.get("GROQ_API_KEY");
  if (!key) return json(503, { error: "off" });
  const who = await hash(`saldovero:${paid.id}`);
  const minute = Math.floor(Date.now() / 60000);
  const known = b.step === 2 && typeof b.ticket === "string" &&
    [await seal(who, question, minute), await seal(who, question, minute - 1)].includes(b.ticket);
  if (!known) {
    const [day, month] = LIMITS[paid.country] ?? USUAL;
    const { data: turn, error } = await admin().rpc("take_turn", {
      p_who: who, p_mine: day, p_month: month, p_all: ALL_DAY,
    });
    if (error) {
      console.error("take_turn", error.code);
      return json(503, { error: "busy" });
    }
    if (turn === "all") return json(503, { error: "busy" });
    if (turn !== "ok") return json(429, { error: "limit", month: turn === "month" });
  }

  try {
    if (b.step === 1) {
      const r = await understand({ key, question, records: b.records, past });
      return r ? json(200, { ...r, ticket: await seal(who, question, minute) }) : json(503, { error: "busy" });
    }
    const r = await write({
      key, lang, question, values, findings: texts(b.findings, 40, 600), results: texts(b.results, 4, 900),
      past, linked, home: b.home === true,
    });
    return r ? json(200, r) : json(503, { error: "busy" });
  } catch (e) {
    console.error("saldo", (e as Error).name);
    return json(502, { error: "model" });
  }
});
