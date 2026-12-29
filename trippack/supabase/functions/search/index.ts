// Supabase Edge Function: search
// Proxies openrouteservice geocode search (submit-based, debounced, cached).
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { checkRateLimit, corsHeaders, getCache, jsonResponse, requireUser, setCache } from "../_shared/common.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const { user, admin, error } = await requireUser(req);
  if (error || !user || !admin) return jsonResponse({ error }, 401);

  const allowed = await checkRateLimit(admin, user.id, "search", 20);
  if (!allowed) return jsonResponse({ error: "Rate limit exceeded." }, 429);

  const body = await req.json().catch(() => null);
  const text = String(body?.text ?? "").trim();
  if (text.length < 2 || text.length > 120) {
    return jsonResponse({ error: "Search query must be 2 to 120 characters." }, 400);
  }

  const nearLat = Number(body?.near?.lat);
  const nearLng = Number(body?.near?.lng);
  const hasNear = Number.isFinite(nearLat) && Number.isFinite(nearLng);

  const cacheKey = `search:${text.toLowerCase()}:${hasNear ? `${nearLat.toFixed(2)},${nearLng.toFixed(2)}` : "any"}`;
  const cached = await getCache(admin, cacheKey);
  if (cached) return jsonResponse({ results: cached, cached: true });

  const orsKey = Deno.env.get("ORS_API_KEY");
  if (!orsKey) return jsonResponse({ error: "ORS_API_KEY secret is not configured." }, 500);

  const params = new URLSearchParams({
    api_key: orsKey,
    text,
    size: "10",
  });
  if (hasNear) {
    params.set("focus.point.lat", String(nearLat));
    params.set("focus.point.lon", String(nearLng));
  }

  const res = await fetch(`https://api.openrouteservice.org/geocode/search?${params.toString()}`, {
    headers: { "User-Agent": "TripPack/1.0" },
  });
  if (!res.ok) {
    return jsonResponse({ error: "Place search failed" }, 502);
  }

  const raw = await res.json();
  const results = (raw?.features ?? []).map((f: Record<string, unknown>) => {
    const geom = f.geometry as { coordinates?: number[] } | undefined;
    const props = f.properties as Record<string, unknown> | undefined;
    const coords = geom?.coordinates ?? [0, 0];
    return {
      id: String(props?.id ?? `${coords[1]},${coords[0]}`),
      osm_id: String(props?.source_id ?? props?.id ?? ""),
      name: String(props?.name ?? props?.label ?? "Place"),
      label: String(props?.label ?? ""),
      category: String(props?.layer ?? "place"),
      lat: Number(coords[1] ?? 0),
      lng: Number(coords[0] ?? 0),
    };
  });

  await setCache(admin, cacheKey, "openrouteservice_geocode", results, 60 * 60 * 6);
  return jsonResponse({ results });
});
