import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { randomUUID } from "node:crypto";
import { pool } from "./db.js";

function sendJson(res: ServerResponse, status: number, body: unknown) {
  res.writeHead(status, {
    "Content-Type": "application/json",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "content-type",
    "Access-Control-Allow-Methods": "GET,POST,DELETE,OPTIONS",
  });
  res.end(JSON.stringify(body));
}

async function readJson(req: IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
  }
  const text = Buffer.concat(chunks).toString("utf8");
  return text ? (JSON.parse(text) as Record<string, unknown>) : {};
}

const server = createServer(async (req, res) => {
  const method = req.method ?? "GET";
  const url = new URL(req.url ?? "/", "http://localhost");

  if (method === "OPTIONS") {
    return sendJson(res, 204, {});
  }

  try {
    if (method === "GET" && url.pathname === "/health") {
      const { rows } = await pool.query<{ now: string; db: string }>(
        "select now()::text as now, current_database() as db",
      );
      return sendJson(res, 200, {
        ok: true,
        database: rows[0].db,
        server_time: rows[0].now,
        branch: process.env.NEON_BRANCH ?? "unknown",
      });
    }

    if (method === "GET" && url.pathname === "/trips") {
      const { rows } = await pool.query(
        `select id, title, start_date, end_date, owner_id, invite_code, plan_version, day_start_time, finalised, updated_at
         from public.trips
         where deleted_at is null
         order by updated_at desc
         limit 100`,
      );
      return sendJson(res, 200, { trips: rows });
    }

    if (method === "POST" && url.pathname === "/trips") {
      const body = await readJson(req);
      const id = String(body.id ?? randomUUID());
      const title = String(body.title ?? "").trim();
      const startDate = String(body.start_date ?? "");
      const endDate = String(body.end_date ?? "");
      const inviteCode = String(
        body.invite_code ?? randomUUID().replace(/-/g, "").slice(0, 8).toUpperCase(),
      );

      if (!title || !startDate || !endDate) {
        return sendJson(res, 400, { error: "title, start_date, and end_date are required" });
      }

      const { rows } = await pool.query(
        `insert into public.trips (id, title, start_date, end_date, invite_code)
         values ($1, $2, $3, $4, $5)
         on conflict (id) do update set
           title = excluded.title,
           start_date = excluded.start_date,
           end_date = excluded.end_date
         returning id, title, start_date, end_date, invite_code, plan_version, updated_at`,
        [id, title, startDate, endDate, inviteCode],
      );
      return sendJson(res, 201, { trip: rows[0] });
    }

    const deleteMatch = url.pathname.match(/^\/trips\/([^/]+)$/);
    if (method === "DELETE" && deleteMatch) {
      const tripId = deleteMatch[1];
      await pool.query(
        "update public.trips set deleted_at = now() where id = $1",
        [tripId],
      );
      return sendJson(res, 200, { deleted: true, id: tripId });
    }

    const stopsMatch = url.pathname.match(/^\/trips\/([^/]+)\/stops$/);
    if (method === "GET" && stopsMatch) {
      const { rows } = await pool.query(
        `select id, trip_id, day_index, position, name, lat, lng, category, visit_minutes, note, visited_at, skipped, osm_id, updated_at
         from public.stops
         where trip_id = $1 and deleted_at is null
         order by day_index asc, position asc`,
        [stopsMatch[1]],
      );
      return sendJson(res, 200, { stops: rows });
    }

    return sendJson(res, 404, { error: "Not found" });
  } catch (err) {
    console.error("API error:", err);
    return sendJson(res, 500, { error: "Internal server error" });
  }
});

const port = Number(process.env.PORT ?? 8787);
server.listen(port, () => {
  console.log(`TripPack Neon API listening on http://localhost:${port}`);
});
