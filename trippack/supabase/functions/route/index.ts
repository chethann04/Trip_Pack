// Supabase Edge Function: route
// Proxies openrouteservice (api.heigit.org) directions API with auth, validation, rate limiting, and caching.
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { checkRateLimit, corsHeaders, getCache, jsonResponse, requireUser, setCache } from "../_shared/common.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const { user, admin, error } = await requireUser(req);
  if (error || !user || !admin) return jsonResponse({ error }, 401);

  const allowed = await checkRateLimit(admin, user.id, "route", 20);
  if (!allowed) return jsonResponse({ error: "Rate limit exceeded. Try again in a minute." }, 429);

  const body = await req.json().catch(() => null);
  const stops = Array.isArray(body?.stops) ? body.stops : [];
  if (stops.length < 2 || stops.length > 25) {
    return jsonResponse({ error: "Provide between 2 and 25 stops." }, 400);
  }

  const coordinates: number[][] = [];
  for (const s of stops) {
    const lat = Number(s?.lat);
    const lng = Number(s?.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
      return jsonResponse({ error: "Invalid stop coordinates." }, 400);
    }
    coordinates.push([lng, lat]);
  }

  const cacheKey = `route:${coordinates.map(([lng, lat]) => `${lat.toFixed(4)},${lng.toFixed(4)}`).join(";")}`;
  const cached = await getCache(admin, cacheKey);
  if (cached) return jsonResponse({ ...cached, cached: true });

  const orsKey = Deno.env.get("ORS_API_KEY");
  if (!orsKey) return jsonResponse({ error: "ORS_API_KEY secret is not configured." }, 500);

  const orsRes = await fetch("https://api.openrouteservice.org/v2/directions/driving-car/geojson", {
    method: "POST",
    headers: {
      "Authorization": orsKey,
      "Content-Type": "application/json",
      "User-Agent": "TripPack/1.0 (https://github.com/trippack)",
    },
    body: JSON.stringify({
      coordinates,
      instructions: true,
      units: "m",
    }),
  });

  if (!orsRes.ok) {
    const detail = await orsRes.text();
    return jsonResponse({ error: "Routing provider failed", detail }, 502);
  }

  const raw = await orsRes.json();
  const feature = raw?.features?.[0];
  const segments = feature?.properties?.segments ?? [];
  const lineCoords: number[][] = feature?.geometry?.coordinates ?? [];

  const legs = segments.map((seg: Record<string, unknown>) => ({
    distance_m: Number(seg.distance ?? 0),
    duration_s: Number(seg.duration ?? 0),
    steps: Array.isArray(seg.steps)
      ? seg.steps.map((st: Record<string, unknown>) => ({
          instruction: String(st.instruction ?? ""),
          distance_m: Number(st.distance ?? 0),
          duration_s: Number(st.duration ?? 0),
          type: Number(st.type ?? 0),
        }))
      : [],
  }));

  const payload = {
    polyline: lineCoords.map(([lng, lat]) => [lat, lng]), // [lat, lng] for Flutter MapLibre
    distance_m: Number(feature?.properties?.summary?.distance ?? 0),
    duration_s: Number(feature?.properties?.summary?.duration ?? 0),
    legs,
    fetched_at: new Date().toISOString(),
  };

  await setCache(admin, cacheKey, "openrouteservice", payload, 60 * 60 * 24);
  return jsonResponse(payload);
});
