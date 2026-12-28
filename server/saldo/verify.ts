// Apple'ın imzaladığı abonelik belgesini (StoreKit 2 JWS) doğrular.
import * as x509 from "npm:@peculiar/x509@1.12.3";

export const APPLE_ROOT_G3 =
  "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";
// Mağaza belgelerini imzalayan sertifikalara özgü işaretler. Aynı köke bağlı
// başka Apple sertifikaları (geliştiricilerin elinde olanlar) böyle elenir.
const LEAF_OID = "1.2.840.113635.100.6.11.1";
const MIDDLE_OID = "1.2.840.113635.100.6.2.1";

const bytes = (s: string) => {
  const b = atob(s.replace(/-/g, "+").replace(/_/g, "/"));
  return Uint8Array.from(b, (c) => c.charCodeAt(0));
};
const text = (s: string) => JSON.parse(new TextDecoder().decode(bytes(s)));
const hex = (b: ArrayBuffer) =>
  [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");

export interface Paid {
  id: string;
  /** Mağaza ülkesi (TUR, USA); TestFlight denemesinde boş. */
  country: string;
}

/** Geçerli, süresi dolmamış, iade edilmemiş abonelik değilse null. */
export async function verifyPaid(
  jws: unknown,
  opts: { bundleId: string; products: string[]; root?: string; now?: number },
): Promise<Paid | null> {
  try {
    if (typeof jws !== "string" || jws.length > 12000) return null;
    const [h, p, s, extra] = jws.split(".");
    if (!h || !p || !s || extra !== undefined) return null;
    const head = text(h);
    if (head.alg !== "ES256" || !Array.isArray(head.x5c) || head.x5c.length !== 3) {
      return null;
    }
    const [leaf, middle, root] = head.x5c.map((c: string) =>
      new x509.X509Certificate(c)
    );
    const now = new Date(opts.now ?? Date.now());
    if (hex(await root.getThumbprint("SHA-256")) !== (opts.root ?? APPLE_ROOT_G3)) {
      return null;
    }
    for (const c of [leaf, middle, root]) {
      if (now < c.notBefore || now > c.notAfter) return null;
    }
    if (!leaf.getExtension(LEAF_OID) || !middle.getExtension(MIDDLE_OID)) return null;
    if (!await middle.verify({ publicKey: root.publicKey, date: now })) return null;
    if (!await leaf.verify({ publicKey: middle.publicKey, date: now })) return null;
    const key = await crypto.subtle.importKey(
      "spki",
      leaf.publicKey.rawData,
      { name: "ECDSA", namedCurve: "P-256" },
      false,
      ["verify"],
    );
    const ok = await crypto.subtle.verify(
      { name: "ECDSA", hash: "SHA-256" },
      key,
      bytes(s),
      new TextEncoder().encode(`${h}.${p}`),
    );
    if (!ok) return null;
    const t = text(p);
    if (t.bundleId !== opts.bundleId || !opts.products.includes(t.productId)) return null;
    if (t.revocationDate) return null;
    if (typeof t.expiresDate !== "number" || t.expiresDate <= now.getTime()) return null;
    if (t.environment !== "Production" && t.environment !== "Sandbox") return null;
    return t.originalTransactionId ? {
      id: String(t.originalTransactionId),
      country: t.environment === "Production" ? String(t.storefront ?? "") : "",
    } : null;
  } catch {
    return null;
  }
}
