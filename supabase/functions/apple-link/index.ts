// Stores the user's Sign in with Apple refresh token so Delete Account can revoke it.
// Deploy:  supabase functions deploy apple-link
// Secrets: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY (.p8 text), APPLE_CLIENT_ID (= Paya.Paya)
// Uses the default SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY secrets.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { appleClientSecret } from "../_shared/apple.ts";

Deno.serve(async (req) => {
  const auth = req.headers.get("Authorization") ?? "";
  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
  const { data: { user }, error } = await admin.auth.getUser(auth.replace("Bearer ", ""));
  if (error || !user) return new Response("unauthorized", { status: 401 });

  let code = "";
  try { code = String((await req.json()).authorization_code ?? ""); } catch { /* ignore */ }
  if (!code) return new Response("missing code", { status: 400 });

  try {
    const res = await fetch("https://appleid.apple.com/auth/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        client_id: Deno.env.get("APPLE_CLIENT_ID")!,
        client_secret: await appleClientSecret(),
        code,
        grant_type: "authorization_code",
      }),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok || !body.refresh_token) {
      console.error("apple token exchange failed", res.status, body?.error);
      return new Response("apple exchange failed", { status: 502 });
    }
    const { error: upErr } = await admin.from("apple_tokens").upsert({
      user_id: user.id, refresh_token: body.refresh_token, updated_at: new Date().toISOString(),
    });
    if (upErr) {
      console.error("apple_tokens upsert failed", upErr.code);
      return new Response("store failed", { status: 500 });
    }
    return new Response(JSON.stringify({ ok: true }), { headers: { "Content-Type": "application/json" } });
  } catch (e) {
    console.error("apple-link error", String(e));
    return new Response("error", { status: 500 });
  }
});
