// Apple StoreKit 2 signed-transaction (JWS) verification. Pure web-crypto, no Deno-only APIs,
// so the same file runs under Deno (edge function) and Node 22 (tests).
//
// Trust: the JWS header carries x5c = [leaf, intermediate, root]. We require
//   1. exactly 3 certs, and SHA-256(root DER) == pinned Apple Root CA - G3 fingerprint,
//   2. root is self-signed, intermediate signed by root, leaf signed by intermediate (ECDSA),
//   3. subject/issuer names chain, all certs valid at the signing time,
//   4. Apple marker extensions: leaf 1.2.840.113635.100.6.11.1, intermediate 1.2.840.113635.100.6.2.1,
//   5. the JWS signature (ES256) verifies with the leaf key.

// SHA-256 of Apple Root CA - G3 (DER). Published at https://www.apple.com/certificateauthority/
// Verify yourself:  curl -s https://www.apple.com/certificateauthority/AppleRootCA-G3.cer | openssl dgst -sha256
export const APPLE_ROOT_CA_G3_SHA256 =
  "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179";

const OID_ECDSA_SHA256 = "1.2.840.10045.4.3.2";
const OID_ECDSA_SHA384 = "1.2.840.10045.4.3.3";
const OID_EC_PUBLIC_KEY = "1.2.840.10045.2.1";
const OID_P256 = "1.2.840.10045.3.1.7";
const OID_P384 = "1.3.132.0.34";
const OID_APPLE_LEAF = "1.2.840.113635.100.6.11.1";
const OID_APPLE_INTERMEDIATE = "1.2.840.113635.100.6.2.1";

export const PRODUCT_IDS = ["com.paya.pro.yearly", "com.paya.pro.monthly", "com.paya.pro.lifetime"];

// ---------------- helpers ----------------
export function b64decode(s: string): Uint8Array {
  let t = s.replace(/-/g, "+").replace(/_/g, "/");
  while (t.length % 4) t += "=";
  const bin = atob(t);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
function hex(b: ArrayBuffer): string {
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");
}
function eq(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}

// ---------------- minimal DER parser ----------------
interface Tlv { tag: number; start: number; end: number; hdr: number } // start/end = content range, hdr = offset of tag byte
function readTlv(b: Uint8Array, off: number): Tlv {
  if (off + 2 > b.length) throw new Error("der: truncated");
  const tag = b[off];
  let p = off + 1;
  let len = b[p++];
  if (len & 0x80) {
    const n = len & 0x7f;
    if (n < 1 || n > 4 || p + n > b.length) throw new Error("der: bad length");
    len = 0;
    for (let i = 0; i < n; i++) len = len * 256 + b[p++];
  }
  if (p + len > b.length) throw new Error("der: length overflow");
  return { tag, start: p, end: p + len, hdr: off };
}
function children(b: Uint8Array, t: Tlv): Tlv[] {
  const out: Tlv[] = [];
  let p = t.start;
  while (p < t.end) {
    const c = readTlv(b, p);
    out.push(c);
    p = c.end;
  }
  return out;
}
const raw = (b: Uint8Array, t: Tlv) => b.slice(t.hdr, t.end); // whole TLV
function oid(b: Uint8Array, t: Tlv): string {
  if (t.tag !== 0x06) throw new Error("der: not an OID");
  const bytes = b.slice(t.start, t.end);
  const parts: number[] = [];
  let v = 0;
  for (let i = 0; i < bytes.length; i++) {
    v = v * 128 + (bytes[i] & 0x7f);
    if (!(bytes[i] & 0x80)) {
      if (parts.length === 0) { parts.push(Math.min(2, Math.floor(v / 40))); parts.push(v - parts[0] * 40); } else parts.push(v);
      v = 0;
    }
  }
  return parts.join(".");
}
function derTime(b: Uint8Array, t: Tlv): number {
  const s = new TextDecoder().decode(b.slice(t.start, t.end));
  let m: RegExpMatchArray | null;
  if (t.tag === 0x17) {
    m = s.match(/^(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)Z$/);
    if (!m) throw new Error("der: bad UTCTime");
    const yy = Number(m[1]);
    return Date.UTC(yy >= 50 ? 1900 + yy : 2000 + yy, Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
  }
  if (t.tag === 0x18) {
    m = s.match(/^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)Z$/);
    if (!m) throw new Error("der: bad GeneralizedTime");
    return Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
  }
  throw new Error("der: bad time tag");
}

export interface ParsedCert {
  der: Uint8Array;
  tbs: Uint8Array;
  sigAlg: string;
  sig: Uint8Array;      // DER ECDSA-Sig-Value
  issuer: Uint8Array;
  subject: Uint8Array;
  notBefore: number;
  notAfter: number;
  spki: Uint8Array;
  curve: string;        // curve OID
  extOids: Set<string>;
}

export function parseCert(der: Uint8Array): ParsedCert {
  const cert = readTlv(der, 0);
  if (cert.tag !== 0x30 || cert.end !== der.length) throw new Error("cert: bad outer");
  const [tbsT, algT, sigT] = children(der, cert);
  if (!tbsT || !algT || !sigT || sigT.tag !== 0x03) throw new Error("cert: bad structure");
  const sigAlg = oid(der, children(der, algT)[0]);
  const sig = der.slice(sigT.start + 1, sigT.end); // skip unused-bits byte
  let f = children(der, tbsT);
  if (f[0].tag === 0xa0) f = f.slice(1);          // optional version
  // f: serial, sigAlg, issuer, validity, subject, spki, [extensions...]
  if (f.length < 6) throw new Error("cert: short tbs");
  const validity = children(der, f[3]);
  const spkiT = f[5];
  const spkiKids = children(der, spkiT);
  const algKids = children(der, spkiKids[0]);
  if (oid(der, algKids[0]) !== OID_EC_PUBLIC_KEY) throw new Error("cert: not an EC key");
  const curve = oid(der, algKids[1]);
  const extOids = new Set<string>();
  for (const x of f.slice(6)) {
    if (x.tag !== 0xa3) continue;
    const seq = children(der, x)[0];
    for (const e of children(der, seq)) extOids.add(oid(der, children(der, e)[0]));
  }
  return {
    der, tbs: raw(der, tbsT), sigAlg, sig,
    issuer: raw(der, f[2]), subject: raw(der, f[4]),
    notBefore: derTime(der, validity[0]), notAfter: derTime(der, validity[1]),
    spki: raw(der, spkiT), curve, extOids,
  };
}

/** DER ECDSA-Sig-Value -> raw r||s of fixed size. */
export function derSigToRaw(sig: Uint8Array, size: number): Uint8Array {
  const seq = readTlv(sig, 0);
  if (seq.tag !== 0x30) throw new Error("sig: bad");
  const [r, s] = children(sig, seq);
  const out = new Uint8Array(size * 2);
  for (const [i, t] of [[0, r], [1, s]] as const) {
    let v = sig.slice(t.start, t.end);
    while (v.length > size && v[0] === 0) v = v.slice(1);
    if (v.length > size) throw new Error("sig: too long");
    out.set(v, i * size + (size - v.length));
  }
  return out;
}

async function importEc(spki: Uint8Array, curveOid: string): Promise<CryptoKey> {
  const namedCurve = curveOid === OID_P256 ? "P-256" : curveOid === OID_P384 ? "P-384" : "";
  if (!namedCurve) throw new Error("unsupported curve");
  return await crypto.subtle.importKey("spki", spki, { name: "ECDSA", namedCurve }, false, ["verify"]);
}

async function certSignedBy(cert: ParsedCert, issuer: ParsedCert): Promise<boolean> {
  const hash = cert.sigAlg === OID_ECDSA_SHA256 ? "SHA-256" : cert.sigAlg === OID_ECDSA_SHA384 ? "SHA-384" : "";
  if (!hash) return false;
  const size = issuer.curve === OID_P256 ? 32 : 48;
  const key = await importEc(issuer.spki, issuer.curve);
  return await crypto.subtle.verify({ name: "ECDSA", hash }, key, derSigToRaw(cert.sig, size), cert.tbs);
}

/** Verifies x5c chain to the pinned Apple root. `atMs` = time to check validity at. Returns the leaf. */
export async function verifyChain(x5c: unknown, atMs: number, pinnedSha256 = APPLE_ROOT_CA_G3_SHA256): Promise<ParsedCert> {
  if (!Array.isArray(x5c) || x5c.length !== 3 || x5c.some((c) => typeof c !== "string")) throw new Error("chain: need 3 certs");
  const ders = (x5c as string[]).map((c) => Uint8Array.from(atob(c), (ch) => ch.charCodeAt(0)));
  const [leaf, inter, root] = ders.map(parseCert);
  // pin
  const fp = hex(await crypto.subtle.digest("SHA-256", root.der));
  if (fp !== pinnedSha256.toLowerCase().replace(/[^0-9a-f]/g, "")) throw new Error("chain: root not pinned Apple Root CA G3");
  // names chain
  if (!eq(leaf.issuer, inter.subject) || !eq(inter.issuer, root.subject) || !eq(root.issuer, root.subject)) throw new Error("chain: names do not chain");
  // signatures
  if (!(await certSignedBy(root, root))) throw new Error("chain: root self-signature bad");
  if (!(await certSignedBy(inter, root))) throw new Error("chain: intermediate signature bad");
  if (!(await certSignedBy(leaf, inter))) throw new Error("chain: leaf signature bad");
  // validity
  for (const c of [leaf, inter, root]) if (atMs < c.notBefore || atMs > c.notAfter) throw new Error("chain: certificate not valid at signing time");
  // Apple marker extensions
  if (!leaf.extOids.has(OID_APPLE_LEAF)) throw new Error("chain: leaf lacks Apple marker");
  if (!inter.extOids.has(OID_APPLE_INTERMEDIATE)) throw new Error("chain: intermediate lacks Apple marker");
  return leaf;
}

export interface Verified {
  productId: string;
  expiresAt: Date | null;       // null = lifetime
  originalTransactionId: string;
  revoked: boolean;
  revokedAt: Date | null;
  environment: string;
}
export interface VerifyOptions {
  bundleId: string;
  now?: number;
  pinnedSha256?: string;
  allowSandbox?: boolean;
}

/** Throws on anything wrong. Returns the entitlement facts. Revoked/expired are reported, not thrown. */
export async function verifyTransactionJws(jws: string, opts: VerifyOptions): Promise<Verified> {
  const now = opts.now ?? Date.now();
  const parts = jws.split(".");
  if (parts.length !== 3) throw new Error("jws: shape");
  const header = JSON.parse(new TextDecoder().decode(b64decode(parts[0])));
  if (header.alg !== "ES256") throw new Error("jws: alg must be ES256");
  const payload = JSON.parse(new TextDecoder().decode(b64decode(parts[1])));
  const signedMs = typeof payload.signedDate === "number" ? payload.signedDate : now;
  if (signedMs > now + 5 * 60_000) throw new Error("jws: signed in the future");
  const leaf = await verifyChain(header.x5c, signedMs, opts.pinnedSha256);
  const key = await importEc(leaf.spki, leaf.curve);
  const sig = b64decode(parts[2]);
  if (sig.length !== 64) throw new Error("jws: bad signature length");
  const ok = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, sig, new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
  if (!ok) throw new Error("jws: signature invalid");

  if (payload.bundleId !== opts.bundleId) throw new Error("jws: wrong bundle id");
  if (!PRODUCT_IDS.includes(payload.productId)) throw new Error("jws: unknown product");
  const env = String(payload.environment ?? "");
  if (env !== "Production" && !(opts.allowSandbox !== false && env === "Sandbox")) throw new Error("jws: environment not allowed");
  const otid = String(payload.originalTransactionId ?? "");
  if (!/^\d{1,30}$/.test(otid)) throw new Error("jws: bad original transaction id");

  const revokedAt = typeof payload.revocationDate === "number" ? new Date(payload.revocationDate) : null;
  let expiresAt: Date | null = null;
  if (payload.productId !== "com.paya.pro.lifetime") {
    if (typeof payload.expiresDate !== "number") throw new Error("jws: subscription without expiry");
    expiresAt = new Date(payload.expiresDate);
  }
  return { productId: payload.productId, expiresAt, originalTransactionId: otid, revoked: revokedAt !== null, revokedAt, environment: env };
}

/** True if the verified transaction currently grants Pro. */
export function grantsPro(v: Verified, now = Date.now()): boolean {
  if (v.revoked) return false;
  return v.expiresAt === null || v.expiresAt.getTime() > now;
}
