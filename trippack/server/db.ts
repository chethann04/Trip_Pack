import dotenv from "dotenv";
import pg from "pg";

// Load .env.local first (written by `neon env pull` / `neon deploy`), then .env fallback
dotenv.config({ path: ".env.local" });
dotenv.config({ path: ".env" });

const connectionString = process.env.DATABASE_URL;
if (!connectionString) {
  throw new Error(
    "Missing DATABASE_URL. Run `neon deploy` or `neon env pull` to populate .env.local.",
  );
}

/**
 * Shared pooled Postgres client (PgBouncer -pooler endpoint).
 * Per Neon best practices, use DATABASE_URL for application queries and
 * DATABASE_URL_UNPOOLED strictly for schema migrations.
 */
export const pool = new pg.Pool({
  connectionString,
  max: 10,
  idleTimeoutMillis: 30_000,
  connectionTimeoutMillis: 10_000,
});
