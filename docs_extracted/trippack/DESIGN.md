# TripPack: Design

## Principles
1. **Trust:** the user always knows what works offline and how old the data is.
2. **Glanceable:** readable in sunlight, usable with one hand, in a moving vehicle (as a passenger).
3. **Map first** during travel; **list first** during planning.

## Tokens
Keep colours subtle: soft, muted tones, mostly neutral surfaces. Colour is for meaning and the main action, not decoration. No bright gradients.

| Token | Light | Dark |
|-------|-------|------|
| primary (muted sage) | #4F6F64 | #A3C2B6 |
| on-primary | #FFFFFF | #173029 |
| accent (route line, dusty terracotta) | #A8654A | #D9A28A |
| background | #F6F5F2 | #141615 |
| surface | #FFFFFF | #1D201F |
| text | #252B29 | #E4E7E5 |
| text-muted | #5F6865 | #A5ADAA |
| warning | #7D6330 | #D8C08A |
| danger | #9C4A45 | #E0A6A1 |

- Font: Inter (bundled, so it works offline). Sizes 14, 16, 20, 28.
- Spacing: 4, 8, 12, 16, 24. Corner radius: 12. Touch targets: at least 48 dp.
- Draw the route line 5 dp wide with a white outline so it stays visible in sunlight.
- Material 3. Never use colour alone to show a status; add icon and text.

## Screens
1. **Trips home:** trip cards with dates and status chip. Buttons: "New trip", "Join with code".
2. **New trip:** title, dates.
3. **Planner:** day tabs; draggable stop list with time, leg distance and weather icon; map toggle; "Add place"; "Update route".
4. **Add place:** search box, results, "Pick on map".
5. **Place sheet:** name, category, weather, visit duration, note, "Add to Day N" / "Remove".
6. **Review plan:** total distance, drive time, per-day summary, rain warnings, "Finalise".
7. **Download pack:** checklist (plan, route, weather, each map area with size and button), storage needed.
8. **Trip mode:** full map, GPS dot, bottom sheet with next stop, distance by route, "Visited" and "Skip", directions list.
9. **Nearby** (Phase 2): filter chips, "Good in rain" filter, caution text on cards.
10. **Share:** invite code, members.

## Status chips
| State | Text |
|-------|------|
| Not downloaded | "Not saved for offline" |
| Downloading | "Downloading 2 of 3" |
| Complete | "Ready offline ✓" |
| Plan changed | "Route outdated · Update when online" |
| No network | "Offline" (neutral, not an error) |

## Required states on every screen
Loading, empty, error with retry, offline.

## Copy
Short and plain. Say what to do: "Connect to the internet to search places."
Weather: "Rain likely · forecast from 2 h ago". Rain caution: "Check locally before visiting water spots or trails."
