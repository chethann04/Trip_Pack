// Supabase Edge Function: suggest
// AI suggestions contract: ranks ONLY supplied candidate place IDs, never invents places,
// never calls any place "safe", and sends no personal data to the LLM.
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { checkRateLimit, corsHeaders, jsonResponse, requireUser } from "../_shared/common.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const { user, admin, error } = await requireUser(req);
  if (error || !user || !admin) return jsonResponse({ error }, 401);

  const allowed = await checkRateLimit(admin, user.id, "suggest", 10);
  if (!allowed) return jsonResponse({ error: "Rate limit exceeded." }, 429);

  const body = await req.json().catch(() => null);
  const candidates = Array.isArray(body?.candidates) ? body.candidates : [];
  if (candidates.length === 0) return jsonResponse({ suggestions: [] });

  const allowedIds = new Set<string>(candidates.map((c: { id?: string }) => String(c?.id ?? "")));
  const location = String(body?.location ?? "trip area");
  const date = String(body?.date ?? "");
  const forecastSummary = String(body?.forecast_summary ?? "unknown");
  const preferences = String(body?.preferences ?? "general sightseeing");

  const geminiKey = Deno.env.get("GEMINI_API_KEY");
  const model = Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite";
  if (!geminiKey) {
    return jsonResponse({ error: "GEMINI_API_KEY not configured", suggestions: [] }, 503);
  }

  const sanitizedCandidates = candidates.slice(0, 25).map((c: Record<string, unknown>) => ({
    id: String(c.id ?? ""),
    name: String(c.name ?? ""),
    category: String(c.category ?? ""),
    distance_km: Number(c.distance_km ?? 0),
  }));

  const prompt = `Rank the best candidate places for a group trip.
Location: ${location}
Date: ${date}
Weather summary: ${forecastSummary}
Group preferences: ${preferences}
Candidates (JSON): ${JSON.stringify(sanitizedCandidates)}

STRICT RULES:
1. Return ONLY a JSON array of objects with keys: "id", "reason", "caution".
2. Every "id" MUST come verbatim from the candidates list above. Do NOT invent places.
3. Never call any place "safe". For waterfalls, streams, viewpoints, or trails in rain, set caution to "Check locally before visiting water spots or trails."
4. Keep reason short and plain (under 15 words).`;

  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${geminiKey}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ parts: [{ text: prompt }] }],
        generationConfig: { responseMimeType: "application/json" },
      }),
    },
  );

  if (!res.ok) {
    return jsonResponse({ error: "AI suggestion unavailable", suggestions: [] }, 502);
  }

  const raw = await res.json();
  const text = raw?.candidates?.[0]?.content?.parts?.[0]?.text ?? "[]";
  let parsed: Array<Record<string, unknown>> = [];
  try {
    const json = JSON.parse(text);
    if (Array.isArray(json)) parsed = json;
  } catch {
    return jsonResponse({ suggestions: [] });
  }

  // Strictly reject any ID not in the supplied candidate list
  const suggestions = parsed
    .filter((item) => allowedIds.has(String(item?.id ?? "")))
    .map((item) => ({
      id: String(item.id),
      reason: String(item.reason ?? "").replace(/\bsafe\b/gi, "suitable"),
      caution: String(item.caution ?? "Check locally before visiting water spots or trails."),
    }));

  return jsonResponse({ suggestions });
});
