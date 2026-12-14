# OpenQuran Habit — backend setup (Supabase)

Optional accounts, private circle leaderboards, challenge sync, gem
likes/comments and cloud backup restore points.

**The app does not need this.** With no backend configured it is fully
local-first: reading, habit tracking, local circle, local backup files
and Google Drive backup all work with no account. Configure this only
if you want cross-device sync and online circles.

Supabase is open source and self-hostable; the hosted free tier is
plenty for a family/community deployment (check current limits at
supabase.com/pricing — free projects pause after inactivity, and
database/storage quotas apply; this schema stores only small rows and
backups capped at 5 MB, newest 10 per user).

---

## 1. Create the project (Sabbir / self-hoster does this)

1. Go to supabase.com, sign up, **New project**. Pick a strong database
   password and a region near your users.
2. Wait for provisioning, then open **SQL Editor**.
3. Run the migrations **in filename order**:
   - `migrations/20261211160000_core_schema.sql`
   - `migrations/20261211160100_user_backups.sql`

   Paste each file's contents and click **Run**. They are idempotent
   where sensible, so re-running during setup is safe.

   Or with the Supabase CLI from this repo root:

   ```bash
   supabase link --project-ref YOUR_PROJECT_REF
   supabase db push
   ```

4. **Authentication → Providers → Email**: enable email/password.
   Decide on "Confirm email": ON is safer for public release (users
   confirm before signing in); OFF is smoother for a private family
   deployment. The app handles both.
5. **Authentication → URL Configuration**: add the app redirect URL
   `app.openquran://login-callback` (used for email confirmation and
   password reset deep links). For Android you must also register that
   scheme in `AndroidManifest.xml` (an intent-filter on MainActivity)
   and for iOS in `Info.plist` (`CFBundleURLSchemes`) before release.
6. Optional: **Authentication → Providers → Google** for Google
   sign-in. That needs a Google Cloud OAuth web client (see the Drive
   section in the main README) pasted into Supabase. Email/password
   works without it.

## 2. Connect the app

Project Settings → API gives you:

- **Project URL** — e.g. `https://abcdefgh.supabase.co`
- **anon public key** — publishable; Row Level Security protects data.

Build/run with both as dart-defines (never commit real values if you
prefer not to, though the anon key is designed to be public):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY

flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

> ⚠️ The **service_role key must never go in the app** or this repo.
> It bypasses Row Level Security. It belongs only on a trusted server
> / in your own admin scripts.

In GitHub Actions, store both values as repository secrets/variables
and pass them the same way.

## 3. What the schema does

| Table | Purpose |
|---|---|
| `profiles` | display name/avatar; auto-created on signup by trigger |
| `reading_days` | per-day verses/seconds/hasanat/pages/goal (checked ranges) |
| `circles` + `circle_members` | private groups, unguessable invite codes |
| `challenge_enrollments` | joined challenges |
| `gem_likes`, `gem_comments`, `reports` | Explore gems + moderation |
| `user_backups` | cloud restore points (same JSON as local backup files, newest 10 kept, 5 MB cap) |

RPCs (all require authentication): `create_circle(name)`,
`join_circle_by_code(code)`, `circle_leaderboard(circle_id, 'week'|'all')`,
`gem_like_count(gem_id)`, `delete_my_data()`.

### Privacy / RLS model

- Row Level Security is **on for every table**, least-privilege:
  your reading days, enrollments, likes and backups are visible only
  to you.
- Leaderboards are **private to circles**: the leaderboard RPC refuses
  non-members, and profiles are readable only by yourself and circle
  co-members. There is no global leaderboard.
- Invite codes are random UUIDs — treat them like passwords; anyone
  with the code can join that circle. Owners can remove members, and
  deleting a circle deletes its memberships.
- Gem comments are readable by any signed-in user (that's the point of
  a shared reflection feed); hidden comments (`is_hidden = true`) are
  visible only to their author.
- Stats are client-reported and trust-based. CHECK constraints reject
  absurd values, but a determined user can inflate their own numbers.
  For a family/friends circle that is the right trade-off; do not run
  prize competitions on it without server-side validation.

### Moderation

Users can report comments from the app (`reports` table). To moderate:
Dashboard → Table Editor → `gem_comments`, set `is_hidden = true` on
the offending row (or delete it). Review `reports` the same way. Only
you (project owner / service role) can see all reports.

## 4. Backup & restore

One versioned JSON format everywhere (`schema_version`, `app_version`,
`exported_at`, SHA-256 `checksum`, `payload` = all local state):

- **Local file** (Settings → Backup & restore → Export backup file):
  `openquran-backup-YYYYMMDD-HHmm.json`, shared via the system share
  sheet — save it to Google Drive, OneDrive, Dropbox, iCloud Files,
  Nextcloud, email, USB, anywhere. Restore picks the file back up
  (including from those cloud apps via Android SAF / iOS Files),
  validates checksum, shows a preview, and offers **Merge**
  (recommended; progress combined, never reduced; this device's
  settings kept) or **Replace**. A pre-restore safety snapshot is kept
  on-device with an Undo option.
- **Google Drive** (in-app): least-privilege `drive.appdata` scope,
  hidden app folder — see main README for Google Cloud setup.
- **Cloud account backup** (this backend): restore points in
  `user_backups`, own-rows-only, newest 10 kept automatically.

Privacy note: a backup contains progress, bookmarks and **notes**.
Cloud/Drive backups are only created when the user explicitly backs up
(or enables Drive auto-backup). Export files are the user's
responsibility — store them somewhere private. Because the app is
open source, anyone can self-host this backend and restore their
backups across devices and installs; nothing is locked in.

## 5. Self-hosting

Supabase is open source: run the same migrations against a self-hosted
Supabase (Docker) or any Postgres 15+ with an `auth` schema compatible
with Supabase Auth, then point `SUPABASE_URL` at it. You are then
responsible for backups of the database itself (pg_dump / provider
snapshots), TLS, and email sending for auth.

## 6. Deleting data

- In-app: Settings → Account (sign out keeps local data; local reset
  is separate). `delete_my_data()` RPC removes all app rows.
- Full account deletion: Dashboard → Authentication → Users → delete.
  Foreign keys cascade to profiles, reading days, circles owned,
  memberships, comments, likes, reports and backups.
- Export before deleting: Settings → Backup & restore → Export file.

## 7. Troubleshooting

- **"Online sync is not configured"** — the build had no dart-defines.
- **Sign-up succeeds but no session** — email confirmation is ON;
  confirm via email, then sign in.
- **Leaderboard empty** — tap Settings → Account → Sync now first;
  reading days sync the last 60 days.
- **Invalid invite code** — codes are case-sensitive; copy exactly.
- **RLS errors in logs** — usually a client querying another user's
  rows directly; use the RPCs for leaderboards.
