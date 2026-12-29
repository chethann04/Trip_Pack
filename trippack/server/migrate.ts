import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import dotenv from "dotenv";
import pg from "pg";

dotenv.config({ path: ".env.local" });
dotenv.config({ path: ".env" });

// Migrations must run over the direct (non-pooled) connection string
const directUrl = process.env.DATABASE_URL_UNPOOLED;
if (!directUrl) {
  throw new Error(
    "Missing DATABASE_URL_UNPOOLED. Run `neon deploy` or `neon env pull` first.",
  );
}

async function migrate() {
  const client = new pg.Client({ connectionString: directUrl });
  await client.connect();
  try {
    const sqlPath = resolve(process.cwd(), "migrations/001_neon_schema.sql");
    const sql = readFileSync(sqlPath, "utf8");
    await client.query(sql);
    const { rows } = await client.query<{ tablename: string }>(
      `select tablename from pg_tables where schemaname = 'public' order by tablename`,
    );
    console.log(
      "Migration applied. Public tables:",
      rows.map((r) => r.tablename).join(", "),
    );
  } finally {
    await client.end();
  }
}

migrate().catch((err) => {
  console.error("Migration failed:", err);
  process.exit(1);
});
