// Edge function: food search through USDA FoodData Central. NOT DEPLOYED.
// Holds the USDA key server-side (secret USDA_API_KEY) so it never ships in the app.
// Input:  POST { "query": "chicken breast" }   (only the search words, nothing else)
// Output: { "foods": [ { id, name, kcal, protein, carbs, fat, fiber } ] }  values per 100 g
// Deploy:  supabase secrets set USDA_API_KEY=...   then   supabase functions deploy food-search
//          (leave JWT verification ON: do NOT use --no-verify-jwt.)
// QA Dec 31: a real signed-in user is required, the same check as the coach function. The public
// anon key alone is a valid JWT too, so it is now refused (401). The app must send the user's
// sign-in token (SupabaseClient.searchFoodsUSDA). Without an account the app still has its
// offline foods and Open Food Facts. Each person also has an hourly limit (USER_HOURLY_LIMIT).
// Free key: https://fdc.nal.usda.gov/api-key-signup  (USDA data is public domain, CC0).
// Limit: USDA allows 1,000 requests per hour per key, so this function keeps its own hourly
// ceiling (HOURLY_CEILING) and a 6 hour answer cache. Over the ceiling it answers 429 and the
// app simply shows the offline foods and Open Food Facts results.
const MAX_BODY_BYTES = 1024;
const HOURLY_CEILING = 800;
const CACHE_TTL_MS = 6 * 60 * 60 * 1000;
const CACHE_MAX = 500;

const JSON_HEADERS = { "Content-Type": "application/json" };
const reply = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: JSON_HEADERS });

const cache = new Map<string, { at: number; foods: unknown[] }>();
let windowStart = Date.now();
let windowCount = 0;

// QA Dec 31: per-person hourly limit, kept in this server instance's memory (no new table).
// It is a fair-use guard so one account cannot use up the shared USDA ceiling above; it resets
// when the instance restarts, which is fine for that purpose.
const USER_HOURLY_LIMIT = 120;
const USER_MAP_MAX = 5000;
const perUser = new Map<string, { start: number; n: number }>();
function userAllowed(uid: string, now: number): boolean {
  const u = perUser.get(uid);
  if (!u || now - u.start > 3_600_000) {
    if (perUser.size >= USER_MAP_MAX) perUser.delete(perUser.keys().next().value as string);
    perUser.set(uid, { start: now, n: 1 });
    return true;
  }
  if (u.n >= USER_HOURLY_LIMIT) return false;
  u.n++;
  return true;
}

// QA Dec 31: same check as coach/index.ts: the role must be a real signed-in user.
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
    if (!r.ok) return null; // the anon key alone has no user, so it is rejected here
    const u = await r.json();
    if (!u?.id || u?.role !== "authenticated" || u?.is_anonymous === true) return null;
    return String(u.id);
  } catch (_) {
    return null;
  }
}

function nutrient(list: any[], numbers: string[]): number {
  for (const n of numbers) {
    const hit = list.find((x) => String(x?.nutrientNumber) === n && typeof x?.value === "number");
    if (hit) return hit.value;
  }
  return 0;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return reply({ error: "method" }, 405);
  const key = Deno.env.get("USDA_API_KEY");
  if (!key) return reply({ error: "not_configured" }, 503);

  // QA Dec 31: signed-in users only, and a per-person hourly limit.
  const uid = await authenticate(req);
  if (!uid) return reply({ error: "unauthorized" }, 401);
  if (!userAllowed(uid, Date.now())) return reply({ error: "busy" }, 429);

  let query = "";
  try {
    const raw = await req.text();
    if (raw.length > MAX_BODY_BYTES) return reply({ error: "too_large" }, 413);
    query = String(JSON.parse(raw)?.query ?? "").trim().toLowerCase().replace(/\s+/g, " ");
  } catch (_) {
    return reply({ error: "bad_request" }, 400);
  }
  if (query.length < 2 || query.length > 80) return reply({ foods: [] });

  const hit = cache.get(query);
  if (hit && Date.now() - hit.at < CACHE_TTL_MS) return reply({ foods: hit.foods });

  const now = Date.now();
  if (now - windowStart > 3_600_000) { windowStart = now; windowCount = 0; }
  if (windowCount >= HOURLY_CEILING) return reply({ error: "busy" }, 429);
  windowCount++;

  const url = new URL("https://api.nal.usda.gov/fdc/v1/foods/search");
  url.searchParams.set("query", query);
  url.searchParams.set("dataType", "Foundation,SR Legacy");
  url.searchParams.set("pageSize", "12");
  url.searchParams.set("api_key", key);

  try {
    const r = await fetch(url, { signal: AbortSignal.timeout(8000) });
    if (!r.ok) return reply({ foods: [] }, r.status === 429 ? 429 : 200);
    const data = await r.json();
    const foods = (data?.foods ?? []).map((f: any) => {
      const list = f?.foodNutrients ?? [];
      return {
        id: f?.fdcId ?? 0,
        name: String(f?.description ?? "").slice(0, 120),
        // 208 = Energy (kcal). Foundation foods often only carry 957/958 (Atwater energy).
        kcal: nutrient(list, ["208", "957", "958"]),
        protein: nutrient(list, ["203"]),
        carbs: nutrient(list, ["205"]),
        fat: nutrient(list, ["204"]),
        fiber: nutrient(list, ["291"]),
      };
    }).filter((f: any) => f.name && (f.kcal > 0 || f.protein > 0));
    if (cache.size >= CACHE_MAX) cache.delete(cache.keys().next().value as string);
    cache.set(query, { at: now, foods });
    return reply({ foods });
  } catch (_) {
    return reply({ foods: [] });
  }
});
