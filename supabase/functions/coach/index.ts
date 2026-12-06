// Edge function: AI session coach. NOT DEPLOYED.
// Holds the Gemini key server-side (secret GEMINI_API_KEY) so it never ships in the app.
// Input: aggregate summary from SessionAdvisor.aiSummary (no raw logs, names or dates).
// Deploy:  supabase secrets set GEMINI_API_KEY=...   then   supabase functions deploy coach
const MODEL = "gemini-2.0-flash"; // change to the model you have access to

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("POST only", { status: 405 });
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) return new Response("not configured", { status: 500 });

  const summary = await req.json();

  // Food modes: return STRICT JSON (ranges, not false precision).
  if (summary?.task === "recipe" || summary?.task === "menu") {
    let text = String(summary?.text ?? "").slice(0, 6000);
    const url = String(summary?.url ?? "");
    if (summary.task === "recipe" && url) {
      try {
        const u = new URL(url);
        const h = u.hostname.toLowerCase();
        const bad = u.protocol !== "https:" || h === "localhost" || h.endsWith(".local") ||
          /^(\d+\.){3}\d+$/.test(h) || h.includes(":");
        if (!bad) {
          const page = await fetch(u.toString(), { redirect: "follow", signal: AbortSignal.timeout(8000) });
          const html = (await page.text()).slice(0, 400000);
          const ld = [...html.matchAll(/<script[^>]*ld\+json[^>]*>([\s\S]*?)<\/script>/gi)].map((m) => m[1]).join(" ").slice(0, 5000);
          const body = html.replace(/<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>|<[^>]+>/g, " ").replace(/\s+/g, " ").slice(0, 4000);
          text = (ld + " " + body).slice(0, 7000);
        }
      } catch (_) { /* fall back to pasted text */ }
    }
    const schema = '{"name":string,"servings":number,"perServing":{"low":{"proteinG":number,"calories":number,"fatG":number,"carbsG":number},' +
      '"mid":{"proteinG":number,"calories":number,"fatG":number,"carbsG":number},"high":{"proteinG":number,"calories":number,"fatG":number,"carbsG":number}},' +
      '"assumptions":[string]}';
    const p2 = summary.task === "recipe"
      ? "Estimate nutrition PER SERVING for this recipe. If servings are not stated, assume 4 and say so in assumptions. "
      : "Estimate nutrition for ONE typical restaurant portion of this dish. State the portion assumed in assumptions. ";
    const prompt = p2 + "Give a realistic LOW to HIGH range (restaurant and home cooking vary by oil, sauce, portion) plus a best guess (mid). " +
      "At most 3 short assumptions. Respond with ONLY JSON matching: " + schema + ". Input: " + text;
    const rr = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }], generationConfig: { responseMimeType: "application/json" } }),
      },
    );
    if (!rr.ok) return new Response("upstream error", { status: 502 });
    const jj = await rr.json();
    const out = jj?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
    return new Response(JSON.stringify({ text: out }), { headers: { "Content-Type": "application/json" } });
  }
  const isHealth = summary?.task === "health";
  const isProgram = summary?.task === "program";
  const prompt = isHealth
    ? "You are a careful health and strength coach. Using ONLY these aggregate averages (last 14 days vs the 14 before, where given), " +
      "write exactly 3 insights. Each must CONNECT at least two data points (for example sleep and training, heart-rate recovery and training load, protein and weight change, " +
      "blood pressure and training load) and end with one concrete action for this week. Max 2 short sentences each, plain words, " +
      "number them 1-3. Describe patterns, never causes. No diagnosis, no medical claims; for blood pressure only say to discuss " +
      "persistent high readings with a doctor. If data is missing, say what to log to unlock a better insight. Data: " + JSON.stringify(summary).slice(0, 4000)
    : isProgram
    ? "You are a careful strength coach reviewing a lifter's last 4 weeks. Use ONLY this aggregate data. " +
      "HARD LIMIT: sessions must stay realistic (about 60-75 minutes): never let any day exceed maxExercisesPerDay exercises, " +
      "and avoid adding exercises to days that already have 6 or more. Prefer swapping, merging or removing before adding. " +
      "Give at most 4 short bullet lines, each starting with one of: SWAP, REMOVE, ADD, KEEP, CARDIO. " +
      "Name the muscle or stalled lift, give a one-line reason, no medical claims. Data: " + JSON.stringify(summary).slice(0, 4000)
    : "You are a careful strength coach. Using ONLY this aggregate data, give at most 3 short " +
    "suggestions (add / remove / replace an exercise, or cardio). One sentence each, plain words, " +
    "no medical claims, no diagnosis. Data: " + JSON.stringify(summary).slice(0, 4000);

  const r = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": key },
      body: JSON.stringify({ contents: [{ parts: [{ text: prompt }] }] }),
    },
  );
  if (!r.ok) return new Response("upstream error", { status: 502 });
  const j = await r.json();
  const text = j?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
  return new Response(JSON.stringify({ text }), { headers: { "Content-Type": "application/json" } });
});
