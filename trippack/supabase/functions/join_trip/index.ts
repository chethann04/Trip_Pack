// Supabase Edge Function: join_trip
// Joins the authenticated user to a trip via a revocable 8+ character invite code, rate-limited.
import { serve } from "https://deno.land/std@0.224.0/http/server.ts";
import { checkRateLimit, corsHeaders, jsonResponse, requireUser } from "../_shared/common.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const { user, admin, error } = await requireUser(req);
  if (error || !user || !admin) return jsonResponse({ error }, 401);

  const allowed = await checkRateLimit(admin, user.id, "join_trip", 8);
  if (!allowed) return jsonResponse({ error: "Too many join attempts. Wait a minute." }, 429);

  const body = await req.json().catch(() => null);
  const code = String(body?.code ?? "").trim().toUpperCase();
  const displayName = String(body?.display_name ?? "Friend").trim().slice(0, 40) || "Friend";

  if (code.length < 8) {
    return jsonResponse({ error: "Invite code must be at least 8 characters." }, 400);
  }

  const { data: trip, error: tripErr } = await admin
    .from("trips")
    .select("id, title, start_date, end_date, owner_id, invite_code, invite_revoked, plan_version, day_start_time, finalised, updated_at")
    .eq("invite_code", code)
    .is("deleted_at", null)
    .maybeSingle();

  if (tripErr || !trip) return jsonResponse({ error: "Trip not found for that code." }, 404);
  if (trip.invite_revoked) return jsonResponse({ error: "That invite code has been revoked." }, 403);

  await admin.from("members").upsert({
    trip_id: trip.id,
    user_id: user.id,
    display_name: displayName,
    role: "member",
    deleted_at: null,
  });

  return jsonResponse({ trip });
});
