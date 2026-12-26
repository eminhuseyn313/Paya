// Deletes the calling user's account and all their data.
// Deploy:  supabase functions deploy delete-account
// Requires the default SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY secrets.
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

  // 0. Sign in with Apple: revoke the stored refresh token (guideline 5.1.1(v)).
  // A failure here is logged but never blocks deletion.
  try {
    const { data: row } = await admin.from("apple_tokens")
      .select("refresh_token").eq("user_id", user.id).maybeSingle();
    if (row?.refresh_token) {
      const res = await fetch("https://appleid.apple.com/auth/revoke", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
          client_id: Deno.env.get("APPLE_CLIENT_ID")!,
          client_secret: await appleClientSecret(),
          token: row.refresh_token,
          token_type_hint: "refresh_token",
        }),
      });
      if (!res.ok) console.error("apple revoke failed", res.status);
      const { error: delTokErr } = await admin.from("apple_tokens").delete().eq("user_id", user.id);
      if (delTokErr) console.error("apple_tokens delete failed", delTokErr.code);
    }
  } catch (e) {
    console.error("apple revoke error", String(e));
  }

  // 1. Every public row owned by the user (see migration delete_user_data).
  const { error: rpcErr } = await admin.rpc("delete_user_data", { uid: user.id });
  if (rpcErr) {
    console.error("delete_user_data failed", rpcErr.code); // S-21: details stay in server logs
    return new Response("deletion failed", { status: 500 });
  }

  // 2. Storage objects under <uid>/ in every bucket.
  const { data: buckets } = await admin.storage.listBuckets();
  for (const b of buckets ?? []) {
    const { data: files } = await admin.storage.from(b.id).list(user.id);
    if (files?.length) {
      await admin.storage.from(b.id).remove(files.map((f) => `${user.id}/${f.name}`));
    }
  }

  // 3. The auth user itself.
  const { error: delErr } = await admin.auth.admin.deleteUser(user.id);
  if (delErr) return new Response(delErr.message, { status: 500 });
  return new Response(JSON.stringify({ ok: true }), { headers: { "Content-Type": "application/json" } });
});
