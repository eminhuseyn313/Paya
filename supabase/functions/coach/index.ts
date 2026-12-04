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
  const prompt =
    "You are a careful strength coach. Using ONLY this aggregate data, give at most 3 short " +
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
