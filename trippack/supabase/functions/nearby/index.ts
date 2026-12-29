// Supabase Edge Function: nearby
// Queries Overpass API (OpenStreetMap) with caching. Light use only.
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { checkRateLimit, corsHeaders, getCache, jsonResponse, requireUser, setCache } from "../_shared/common.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const { user, admin, error } = await requireUser(req);
  if (error || !user || !admin) return jsonResponse({ error }, 401);

  const allowed = await checkRateLimit(admin, user.id, "nearby", 10);
  if (!allowed) return jsonResponse({ error: "Rate limit exceeded." }, 429);

  const body = await req.json().catch(() => null);
  const lat = Number(body?.lat);
  const lng = Number(body?.lng);
  const radius = Math.min(Math.max(Number(body?.radius ?? 10000), 500), 25000);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
    return jsonResponse({ error: "Invalid coordinates." }, 400);
  }

  const cacheKey = `nearby:${lat.toFixed(2)},${lng.toFixed(2)},${Math.round(radius / 1000)}`;
  const cached = await getCache(admin, cacheKey);
  if (cached) return jsonResponse({ places: cached, cached: true });

  const query = `
[out:json][timeout:15];
(
  node["tourism"~"viewpoint|attraction|museum|gallery"](around:${radius},${lat},${lng});
  node["natural"="waterfall"](around:${radius},${lat},${lng});
  node["amenity"~"cafe|restaurant|place_of_worship"](around:${radius},${lat},${lng});
  way["tourism"~"attraction|museum"](around:${radius},${lat},${lng});
);
out center 40;
`;

  const res = await fetch("https://overpass-api.de/api/interpreter", {
    method: "POST",
    headers: {
      "Content-Type": "application/x-www-form-urlencoded",
      "User-Agent": "TripPack/1.0 (https://github.com/trippack)",
    },
    body: `data=${encodeURIComponent(query)}`,
  });

  if (!res.ok) return jsonResponse({ error: "Overpass query failed" }, 502);
  const raw = await res.json();

  const places = (raw?.elements ?? [])
    .filter((el: Record<string, unknown>) => (el.tags as Record<string, unknown> | undefined)?.name)
    .map((el: Record<string, unknown>) => {
      const tags = (el.tags ?? {}) as Record<string, string>;
      const center = (el.center ?? {}) as { lat?: number; lon?: number };
      const pLat = Number(el.lat ?? center.lat ?? lat);
      const pLng = Number(el.lon ?? center.lon ?? lng);
      const category = tags.natural ?? tags.tourism ?? tags.amenity ?? "place";
      return {
        id: `${el.type}/${el.id}`,
        osm_id: `${el.type}/${el.id}`,
        name: tags.name,
        category,
        lat: pLat,
        lng: pLng,
        indoor: category === "museum" || category === "gallery" || category === "cafe" || category === "restaurant",
      };
    });

  await setCache(admin, cacheKey, "overpass", places, 60 * 60 * 24);
  return jsonResponse({ places });
});
