// Edge function: food search through USDA FoodData Central. NOT DEPLOYED.
// Holds the USDA key server-side (secret USDA_API_KEY) so it never ships in the app.
// Input:  POST { "query": "chicken breast" }   (only the search words, nothing else)
// Output: { "foods": [ { id, name, kcal, protein, carbs, fat, fiber } ] }  values per 100 g
// Deploy:  supabase secrets set USDA_API_KEY=...   then   supabase functions deploy food-search
//          (leave JWT verification ON. The app calls it with the public anon key, which is a valid JWT.)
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
