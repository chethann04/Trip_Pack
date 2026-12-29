# TripPack: Technical Requirements (TRD)

Facts about third-party services were checked through web search on 29 Dec 2026. Re-read each provider's current docs and terms before coding against it.

## 1. Stack
| Layer | Choice |
|-------|--------|
| App | Flutter (stable), Android first |
| State | Riverpod |
| Navigation | go_router |
| Local DB (source of truth for the UI) | Drift (SQLite) |
| Map | maplibre_gl (offline regions) + OpenFreeMap "liberty" style |
| Location | geolocator |
| Backend | Supabase: Postgres, anonymous auth, RLS, Edge Functions |
| Routing and place search | openrouteservice (base host api.heigit.org) |
| Nearby places | Overpass API (OpenStreetMap), cached on server |
| Weather | Open-Meteo |
| AI (Phase 2) | Gemini API, model name in config (start with gemini-3.5-flash-lite) |

## 2. Architecture
```
UI -> Riverpod -> Repositories -> Drift (always read from here)
                        |
                   Sync service (online only)
                        |
              Supabase (DB + Edge Functions)
                        |
     openrouteservice / Overpass / Open-Meteo / Gemini
```
- Screens never wait on the network to show saved data.
- API keys live only in Edge Function secrets. The app holds only the Supabase URL and publishable key.

## 3. Map rules (critical)
Never download from tile.openstreetmap.org: its policy forbids offline use.

OpenFreeMap offline download limits (verify at openfreemap.org/tos before coding):
- each download at most 3,000 tiles AND at most 50 MB
- at most 4 parallel requests
- a unique User-Agent identifying the app
- each download is started by the user

Therefore:
- A trip pack is a list of **map areas**, one button each ("Day 1 area", "Day 2 area"). No silent or background tile downloads.
- Build areas from the route polyline with a 3 km margin. Split until each is under 2,500 tiles and an estimated 45 MB.
- Zoom 0 to 14. Estimate tile count before starting and refuse oversize areas.
- Updating a map after a plan change is also a user tap.
- Spike first: confirm maplibre_gl can set the User-Agent and concurrency limit, and that a region still renders in airplane mode after app restart and several days later. If it cannot meet the terms, stop and report. Fallback: Protomaps PMTiles extracts that we host ourselves.

## 4. Data model (local and server)
All ids are client-generated UUIDs. All rows have updated_at and deleted_at (soft delete).

- **trips**: id, title, start_date, end_date, owner_id, invite_code, plan_version
- **members**: trip_id, user_id, display_name, role
- **stops**: id, trip_id, day_index, position (fractional), name, lat, lng, category, visit_minutes, note, visited_at, osm_id
- **routes**: trip_id, day_index, plan_version, polyline, legs_json (distance_m, duration_s, steps), fetched_at
- **weather**: stop_id, date, forecast_json, fetched_at
- **map_areas** (device only): id, trip_id, bounds, region_id, status, bytes, route_version
- **outbox** (device only): pending changes to push

## 5. Sync
- Write to Drift first, add to outbox, push when online.
- Pull rows changed since last sync.
- Conflicts: newest server-received change wins per stop. Deletes are soft.
- Any stop add, remove, move or coordinate change increments plan_version. A route or map area with an older version is "outdated".

## 6. Offline behaviour
| Action | Offline |
|--------|---------|
| View map, route, directions, timeline, saved weather | Yes |
| Mark visited, skip, reorder, delete, add by long-press | Yes, route marked outdated |
| Search places, new route, weather refresh, AI, map download | No, show a clear message |

## 7. Edge Functions
- `route(day stops)` -> polyline, legs
- `search(text, near)` -> places. Debounce; search on submit, not every key.
- `nearby(lat, lng, radius, categories)` -> places, cached
- `suggest(context)` (Phase 2) -> ranked ids from the supplied candidates, with a reason
- `join_trip(code)` -> adds member

Each function requires auth, validates input, rate-limits per user and caches results.

## 8. Limits and licences
- openrouteservice free plan: about 2,000 directions requests a day, 40 a minute. Route only when the user taps "Update route".
- Open-Meteo free API: non-commercial only, under 10,000 calls a day, up to 16 forecast days. A commercial app needs the paid plan.
- Gemini free tier: per-project limits; check current data-use terms. Send no names or contact details.
- Overpass public servers: light use only; cache.
- Show attribution: OpenFreeMap, OpenMapTiles, OpenStreetMap contributors, openrouteservice/HeiGIT, Open-Meteo (CC BY 4.0).

## 9. AI contract (Phase 2)
Input: location, date, forecast summary, group preferences, candidate places [{id, name, category, distance}].
Output JSON: [{id, reason, caution}]. Reject ids not in the input. If the call fails, show the plain nearby list.

## 10. Security
- RLS on every table: only trip members read or write a trip.
- Invite codes: random, at least 8 characters, revocable, join attempts rate-limited.
- Current GPS position stays on the device.
- No secrets in the repo.

## 11. Performance and testing
- Cold start to saved trip under 3 seconds on a mid-range Android phone.
- GPS updates throttled; no background tracking in MVP.
- Unit tests: timeline maths, tile estimate, area splitting, sync conflicts.
- Manual test for every release: download, turn on airplane mode, force-close, reopen, pan along the full route at all zooms.
