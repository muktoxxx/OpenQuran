# OpenQuran → Omni-Core integration (one-way, offline-first)

OpenQuran can report **regular** reading to Omni-Core. It is strictly
one-way: OpenQuran never reads anything back from Omni, and nothing
leaves the device until the user exports JSON or configures sync.

**Free reading is never reported.** Activity reaches the queue only
through the regular-reading store methods (mark ayah read, reading
timer, mark mushaf page read). Free reading calls none of them, so it
cannot disturb regular history or Omni stats.

## How it works

1. Regular reading aggregates into one pending event per local
   calendar day, persisted on-device (`openquran-omni-queue-v1` in
   app storage). It survives app restarts and offline periods.
2. In **Settings → Omni-Core (one-way)** the user can export/share or
   copy the queue as JSON at any time (no server needed).
3. Optionally, the user saves an Omni server URL and a **scoped,
   revocable token**. The app then POSTs the queue on demand
   ("Sync to Omni now") and attempts a sync on app start when a
   queue is waiting. The token is stored only on the device and is
   never included in backups or exports.

## Payload format (version 1)

Export and the sync POST body are the same JSON document:

```json
{
  "schema": "openquran.omni.reading-events",
  "version": 1,
  "exported_at": "2026-12-16T19:30:00.000Z",
  "source": {"app": "OpenQuran", "app_version": "1.0.3"},
  "events": [
    {
      "id": "oq-2026-12-16-9f3ac21b",
      "date": "2026-12-16",
      "minutes": 12.5,
      "seconds": 750,
      "ayahs": 20,
      "pages": [1, 2],
      "page_count": 2,
      "surah_range": {
        "from": {"surah": 1, "ayah": 1},
        "to": {"surah": 2, "ayah": 5}
      }
    }
  ]
}
```

| Field | Meaning |
|---|---|
| `id` | Stable for a pending day-event, unique per event. Omni should deduplicate retries by `id`. After acknowledgement, later reading the same day creates a new event with a new `id`. |
| `date` | Reader's local calendar day, `yyyy-MM-dd`. |
| `minutes` | `seconds / 60`, rounded to 2 decimals. |
| `seconds` | Exact accumulated regular-reading time that day. |
| `ayahs` | Ayahs newly marked read that day (un-marking decrements, floored at 0). |
| `pages` / `page_count` | Sorted mushaf pages touched / their count. |
| `surah_range` | Lowest → highest ayah marked read that day, or `null` (e.g. mushaf-only reading). |

## Sync contract (for the Omni side)

```
POST {serverUrl}/api/integrations/openquran/reading-events
Authorization: Bearer <scoped token>
x-omnicore: 1
Content-Type: application/json

<payload above>
```

- Any **2xx** acknowledges delivery. If the JSON response contains
  `accepted_ids` (or `acked_ids`), only those events are cleared
  from the device queue; otherwise all sent events are cleared.
- Non-2xx or a network error keeps the whole queue for a later
  retry; no reading data is lost.
- Suggested Omni handling: upsert per user by event `id`, then
  surface as a Quran reading habit (minutes/ayahs/pages per day).
  Because a day can arrive as several events (sync, then more
  reading), sum events by `date` rather than replacing the day.

## Limits

- One pending event per day per device; multi-device days arrive as
  separate events (distinct ids) and should be summed.
- Reading time is the in-reader/mushaf timer (5-second ticks while
  the screen is open), same basis as OpenQuran's own stats.
