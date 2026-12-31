// Deletes the calling user's account and all their data.
// Deploy:  supabase functions deploy delete-account
// Requires the default SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY secrets.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { appleClientSecret } from "../_shared/apple.ts";

// QA Dec 31: every file path under `prefix` in one bucket, going into sub-folders and reading
// every page (the old code read one level and at most 100 files). Folders come back with id null.
const PAGE = 100;
const MAX_DEPTH = 10;
const MAX_FILES = 10000;
// deno-lint-ignore no-explicit-any
async function listAllFiles(admin: any, bucket: string, prefix: string, depth = 0, out: string[] = []): Promise<string[]> {
  if (depth > MAX_DEPTH || out.length >= MAX_FILES) return out;
  for (let offset = 0; out.length < MAX_FILES; offset += PAGE) {
    const { data, error } = await admin.storage.from(bucket).list(prefix, {
      limit: PAGE, offset, sortBy: { column: "name", order: "asc" },
    });
    if (error) throw error;
    const items = data ?? [];
    for (const f of items) {
      const path = `${prefix}/${f.name}`;
      if (f.id === null || f.id === undefined) await listAllFiles(admin, bucket, path, depth + 1, out);
      else out.push(path);
    }
    if (items.length < PAGE) break;
  }
  return out;
}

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

  // 2. Storage objects under <uid>/ in every bucket, sub-folders and all pages included.
  // QA Dec 31: recursive + paged; a storage problem is logged and stops the deletion (generic reply).
  try {
    const { data: buckets, error: bErr } = await admin.storage.listBuckets();
    if (bErr) throw bErr;
    for (const b of buckets ?? []) {
      const paths = await listAllFiles(admin, b.id, user.id);
      for (let i = 0; i < paths.length; i += PAGE) {
        const { error: rmErr } = await admin.storage.from(b.id).remove(paths.slice(i, i + PAGE));
        if (rmErr) throw rmErr;
      }
    }
  } catch (e) {
    console.error("storage delete failed", String((e as Error)?.message ?? e));
    return new Response("deletion failed", { status: 500 });
  }

  // 3. The auth user itself.
  // QA Dec 31: the real error stays in the server log; the app gets a generic message.
  const { error: delErr } = await admin.auth.admin.deleteUser(user.id);
  if (delErr) {
    console.error("auth user delete failed", delErr.message);
    return new Response("deletion failed", { status: 500 });
  }
  return new Response(JSON.stringify({ ok: true }), { headers: { "Content-Type": "application/json" } });
});
