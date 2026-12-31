// Edge function: verify a StoreKit 2 signed transaction and record Pro for the signed-in user.
// NOT DEPLOYED. Deploy:  supabase functions deploy verify-purchase   (leave JWT verification ON)
// Needs migration 20261212000100_pro_entitlements.sql.
// Optional secrets: PAYA_BUNDLE_ID (default "Paya.Paya"), PAYA_ALLOW_SANDBOX.
// QA Dec 31: Sandbox (test) purchases are now REFUSED unless PAYA_ALLOW_SANDBOX is exactly "true".
//   TestFlight testers and Apple's App Review both buy with Sandbox. While either is testing, set:
//     supabase secrets set PAYA_ALLOW_SANDBOX=true
//   Without it their test purchase still works in the app, but the server will not record Pro
//   (so the AI coach stays at the free 5 messages a month for them).
// Body: {"jws": "<Transaction.jwsRepresentation>"}  Header: Authorization: Bearer <user JWT>
import { grantsPro, verifyTransactionJws } from "./apple_jws.ts";

const MAX_BODY_BYTES = 16 * 1024;
const JSON_HEADERS = { "Content-Type": "application/json" };
const reply = (body: unknown, status: number) =>
  new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });

// Same check as the coach function: a real signed-in user, not just the public anon key.
async function authenticate(req: Request): Promise<string | null> {
  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return null;
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !anon) return null;
  try {
    const r = await fetch(`${url}/auth/v1/user`, {
      headers: { apikey: anon, Authorization: auth },
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) return null;
    const u = await r.json();
    if (!u?.id || u?.role !== "authenticated" || u?.is_anonymous === true) return null;
    return String(u.id);
  } catch (_) {
    return null;
  }
}

function svcHeaders(svc: string, extra: Record<string, string> = {}) {
  return { apikey: svc, Authorization: `Bearer ${svc}`, "Content-Type": "application/json", ...extra };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply({ error: "POST only" }, 405);
  const url = Deno.env.get("SUPABASE_URL");
  const svc = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !svc) return reply({ error: "not configured" }, 500);

  const uid = await authenticate(req);
  if (!uid) return reply({ error: "unauthorized" }, 401);

  const text = await req.text();
  if (text.length > MAX_BODY_BYTES) return reply({ error: "too large" }, 413);
  let jws = "";
  try { jws = String(JSON.parse(text)?.jws ?? ""); } catch (_) { /* fall through */ }
  if (!jws) return reply({ error: "bad request" }, 400);

  let v;
  try {
    v = await verifyTransactionJws(jws, {
      bundleId: Deno.env.get("PAYA_BUNDLE_ID") ?? "Paya.Paya",
      allowSandbox: Deno.env.get("PAYA_ALLOW_SANDBOX") === "true", // QA Dec 31: off unless set to "true"
    });
  } catch (e) {
    console.log("verify-purchase rejected:", (e as Error).message);
    return reply({ error: "invalid transaction" }, 400);
  }

  try {
    // A refunded purchase: if this account holds that purchase, end its Pro now.
    if (v.revoked) {
      await fetch(
        `${url}/rest/v1/pro_entitlements?user_id=eq.${uid}&original_transaction_id=eq.${v.originalTransactionId}`,
        { method: "DELETE", headers: svcHeaders(svc), signal: AbortSignal.timeout(5000) },
      );
      return reply({ pro: false, reason: "revoked" }, 200);
    }
    if (!grantsPro(v)) return reply({ pro: false, reason: "expired" }, 200);

    // One Apple purchase unlocks one account at a time: latest claim wins.
    await fetch(
      `${url}/rest/v1/pro_entitlements?original_transaction_id=eq.${v.originalTransactionId}&user_id=neq.${uid}`,
      { method: "DELETE", headers: svcHeaders(svc), signal: AbortSignal.timeout(5000) },
    );
    const r = await fetch(`${url}/rest/v1/pro_entitlements?on_conflict=user_id`, {
      method: "POST",
      headers: svcHeaders(svc, { Prefer: "resolution=merge-duplicates,return=minimal" }),
      body: JSON.stringify({
        user_id: uid,
        product_id: v.productId,
        expires_at: v.expiresAt ? v.expiresAt.toISOString() : null,
        original_transaction_id: v.originalTransactionId,
        updated_at: new Date().toISOString(),
      }),
      signal: AbortSignal.timeout(5000),
    });
    if (!r.ok) {
      console.log("verify-purchase upsert failed:", r.status);
      return reply({ error: "could not save" }, 500);
    }
    return reply({ pro: true, product: v.productId, expires_at: v.expiresAt?.toISOString() ?? null }, 200);
  } catch (e) {
    console.log("verify-purchase error:", (e as Error).message);
    return reply({ error: "could not save" }, 500);
  }
});
