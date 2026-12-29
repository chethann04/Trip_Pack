// Shared auth, validation, rate limiting, and cache helpers for TripPack Edge Functions
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

export async function requireUser(req: Request) {
  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return { user: null, admin: null, error: "Missing Authorization header" };

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

  const userClient = createClient(url, anonKey, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data, error } = await userClient.auth.getUser();
  if (error || !data.user) {
    return { user: null, admin: null, error: "Invalid or expired session" };
  }

  const admin = createClient(url, serviceKey);
  return { user: data.user, admin, error: null };
}

export async function checkRateLimit(
  admin: ReturnType<typeof createClient>,
  userId: string,
  bucket: string,
  limitPerMinute: number,
): Promise<boolean> {
  const now = new Date();
  now.setSeconds(0, 0);
  const windowStart = now.toISOString();

  const { data: existing } = await admin
    .from("rate_limits")
    .select("count")
    .eq("user_id", userId)
    .eq("bucket", bucket)
    .eq("window_start", windowStart)
    .maybeSingle();

  if (!existing) {
    await admin.from("rate_limits").insert({
      user_id: userId,
      bucket,
      window_start: windowStart,
      count: 1,
    });
    return true;
  }

  if (existing.count >= limitPerMinute) return false;

  await admin
    .from("rate_limits")
    .update({ count: existing.count + 1 })
    .eq("user_id", userId)
    .eq("bucket", bucket)
    .eq("window_start", windowStart);
  return true;
}

export async function getCache(admin: ReturnType<typeof createClient>, key: string) {
  const { data } = await admin
    .from("api_cache")
    .select("payload, expires_at")
    .eq("cache_key", key)
    .maybeSingle();

  if (!data) return null;
  if (new Date(data.expires_at).getTime() <= Date.now()) return null;
  return data.payload;
}

export async function setCache(
  admin: ReturnType<typeof createClient>,
  key: string,
  provider: string,
  payload: unknown,
  ttlSeconds: number,
) {
  const expiresAt = new Date(Date.now() + ttlSeconds * 1000).toISOString();
  await admin.from("api_cache").upsert({
    cache_key: key,
    provider,
    payload,
    expires_at: expiresAt,
  });
}
