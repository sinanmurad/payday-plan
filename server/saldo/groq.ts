// deno-lint-ignore-file no-explicit-any
// Modele giden tek kapı. Anahtar sunucunun kasasından gelir, burada yazmaz.
const GROQ = "https://api.groq.com/openai/v1/chat/completions";

export async function call(key: string, trace: any, wait: number, body: any): Promise<any> {
  const model = String(body.model);
  trace.calls = (trace.calls ?? 0) + 1;
  try {
    const r = await fetch(GROQ, {
      method: "POST",
      signal: AbortSignal.timeout(wait),
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        ...body,
        ...(model.includes("gpt-oss") ? { include_reasoning: false } : { reasoning_format: "hidden" }),
      }),
    });
    const b = await r.json().catch(() => null);
    if (!r.ok) {
      trace.status = r.status;
      console.error("groq", model, r.status, b?.error?.code ?? b?.error?.type);
      return null;
    }
    trace.tokens = (trace.tokens ?? 0) + (b.usage?.total_tokens ?? 0);
    const t = String(b.choices?.[0]?.message?.content ?? "");
    return JSON.parse(t.slice(t.indexOf("{"), t.lastIndexOf("}") + 1));
  } catch (e) {
    console.error("groq", model, (e as Error).name);
    return null;
  }
}
