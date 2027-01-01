# OpenQuran Habit (Flutter)

A free, open-source, local-first habit-building Quran reader for Android,
iOS and web — built with Flutter. Original name, design and code.
**Not affiliated with Quranly.** No ads, no paywall, no analytics, no
account required.

This is the Flutter successor to the React web v1 in `../open-quran/`,
adding the features identified in the clean-room parity analysis
(`../rea-quranly/output/feature-parity-report.md`).

## Features

- **Onboarding goal contract** — choose a daily verse goal and reminder
  time, accept your contract, start reading
- **Home** — goal ring, streak with **freeze + pause**, weekly tracker,
  levels, badges/achievements, **bonus hasanat** for meeting your goal,
  stats (verses / minutes / pages / hasanat estimate, labelled as an
  estimate), verse of the day with share, continue reading
- **Read** — all 114 surahs; Arabic + translation + transliteration toggle,
  font-size control, light/dark themes, mark-as-read tracking,
  bookmarks, **notes per ayah**, share verse, audio per ayah,
  play surah / play from here with repeat-ayah toggle (5 reciters)
- **Mushaf** — all 604 printed pages, plain or **Tajweed**, light or dark
  page images, swipe (right-to-left), page slider + jump-to-page,
  mark page read, pinch zoom; viewed pages are cached for offline reading
- **Bookmarks** — save **ayahs, whole surahs, or mushaf pages**, organise
  them into **collections** with a **note on each bookmark**, search and
  filter by collection/type, and jump straight to the ayah/surah/page.
  Old bookmarks migrate automatically
- **Search** within your chosen translation; tap a result to open it in
  context
- **Explore / Gems** — original short reflections written for this app,
  with likes/comments on-device, or synced when signed in (with report /
  moderation support)
- **Challenges** — 7-day consistency, 30-day journey, and a 30-day
  Ramadan mode, with join/progress tracked locally and synced when
  signed in
- **Circle** — local family/friends leaderboard (weekly + total verses),
  add buddies, invite share text; plus optional **online circles** with
  invite codes and private leaderboards when a backend is configured
- **Accounts & sync (optional)** — email/password account via Supabase
  (open-source, self-hostable): progress sync, circle leaderboards,
  cloud backups. No account is ever required to read
- **Backup & restore** — one versioned, checksummed JSON backup format
  everywhere: export/import a file (save it to Google Drive, OneDrive,
  Dropbox, iCloud Files, Nextcloud…), **encrypted Google Drive**
  backup to the hidden app folder (same per-user key as below), or
  cloud restore points with an account. Restore
  shows a preview, offers Merge (never reduces progress) or Replace,
  and keeps a pre-restore safety snapshot with Undo
- **Omni-Core integration (one-way, offline-first)** — regular reading
  (date, minutes, ayahs, pages, surah range) queues on-device for
  Omni-Core; export/share JSON anytime, or sync to your own Omni server
  with a scoped token. Free reading is never queued. Payload + sync
  contract: [docs/OMNI_INTEGRATION.md](docs/OMNI_INTEGRATION.md)
- **Encrypted backup (Sia / S3)** — client-side ChaCha20-Poly1305
  encryption with a **per-user private key** (generated on-device, shown
  once, exportable key file, never sent to the server; restore requires
  your own key), uploaded to Sia via an S3-compatible gateway (s3d) or
  any S3 storage. No Dart Sia SDK exists, so the hosted Sia app is not
  directly usable — see [docs/SIA_S3_BACKUP.md](docs/SIA_S3_BACKUP.md)
- **Settings** — 19 translations (Bengali bundled offline, default), 5 reciters, theme, font size,
  transliteration, daily reminder time with local notifications,
  export/import all data as JSON (share sheet or clipboard), full reset
- **Local-first** — progress is stored on-device in SharedPreferences.
  The Arabic Quran text (verified Tanzil Uthmani) and the Bengali
  translation (Rowwad, see below) are bundled, so Arabic + Bengali
  reading works fully offline; other translations/transliteration are
  cached after first use.

## Data sources & credits

- **Arabic Quran text: [Tanzil Project](https://tanzil.net) — Quran Text
  (Uthmani, Version 1.1)**, bundled verbatim in the app
  (`assets/quran/tanzil-uthmani.txt`) for offline reading, CC Attribution
  3.0. Verbatim copies only; changing the text is not allowed. Please
  check <https://tanzil.net/updates/> for updates. The text was verified
  ayah-by-ayah (all 6,236 ayahs) against the previously used API edition —
  see [VERIFICATION.md](VERIFICATION.md) and
  `tools/verify_quran_text.py`.
- **Bengali translation (default): Rowwad Translation Center, v1.1.4**,
  via [QuranEnc.com](https://quranenc.com/en/browse/bengali_rwwad),
  bundled unmodified (`assets/quran/bengali-rwwad.json`, incl.
  translator footnotes) for offline reading under QuranEnc.com
  translation terms (no modification/addition/deletion; publisher and
  source credited; version stated; transcript information retained;
  update to latest version; no inappropriate advertisements). This
  asset is **not** covered by the MIT code licence. Verified
  6,236/6,236 ayahs, API vs official CSV identical — see
  [VERIFICATION.md](VERIFICATION.md).
- Other translations, transliteration and translation search:
  [AlQuran Cloud API](https://alquran.cloud/api) (named editions, cached
  on device). Transliteration is not bundled: its provenance is the
  Tanzil translation collection, which is non-commercial-only.
- Recitation audio: Islamic Network CDN (`cdn.islamic.network`)
- Mushaf page images: [SakinaDevGroup](https://github.com/SakinaDevGroup)
  `mushaf-madani-cdn` and `mushaf-tajweed-cdn` (Madani mushaf scans,
  King Fahd Glorious Quran Printing Complex — KFGQPC), served via jsDelivr
- Each translation and the mushaf images carry their own licence/terms —
  check them before redistributing commercially. The Arabic Quran text
  itself is not copyrighted, but typesetting, fonts, translations and
  scans can be.
- Arabic fonts: **DigitalKhatt IndoPak** (Copyright 2024 Amine Anane /
  Tarteel Inc., SIL Open Font License 1.1,
  `assets/fonts/DigitalKhatt-OFL.txt`) is the primary Arabic font;
  **Scheherazade New** (SIL Global, SIL OFL 1.1,
  `assets/fonts/OFL.txt`) remains bundled as fallback for the small
  Uthmani marks DigitalKhatt IndoPak does not include. Font change
  only — the ayah text is unchanged.
- Code in this repository: MIT (see `LICENSE`).

## Run it

```bash
flutter pub get
flutter run                 # device/emulator
flutter test                # habit-logic unit tests
flutter build web           # web build
flutter build apk --release # Android APK (needs Android SDK)
```

Platform folders (`android/`, `ios/`, `web/`) are generated with:

```bash
flutter create --org app.openquran --project-name open_quran_habit --platforms android,ios,web .
```

The GitHub Actions workflow in `.github/workflows/build-apk.yml` does
this automatically, runs `flutter analyze` + `flutter test`, builds a
release APK and uploads it as a workflow artifact. Note: the release APK
is signed with the debug key until you add your own signing config —
required before Play Store submission.

Android permissions to declare in `android/app/src/main/AndroidManifest.xml`:
`INTERNET` (API/audio/mushaf images) and `POST_NOTIFICATIONS` (daily
reminder). The CI workflow adds both if missing.

## Optional backend, accounts & cloud backup

Accounts, online circles/leaderboards, challenge sync, gem
likes/comments and cloud backup restore points run on **Supabase**
(Postgres + Auth + Row Level Security). It is off unless configured —
the app is fully local-first without it.

Full setup guide: [`supabase/README.md`](supabase/README.md). Short version:

1. Create a free Supabase project (or self-host Supabase).
2. Run `supabase/migrations/*.sql` in order (SQL editor or
   `supabase db push`).
3. Enable Email auth; add redirect URL `app.openquran://login-callback`.
4. Build with your project URL + **anon** key (publishable; RLS
   protects the data). Never put the service_role key in the app.

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

Leaderboards are private to circles (no global board), stats are
client-reported/trust-based, and users can export or delete their data.

## Backup & cloud storage

Settings → **Backup & restore** covers every route:

- **Backup file** — `openquran-backup-YYYYMMDD-HHmm.json`
  (versioned + SHA-256 checksum) via the system share sheet / file
  picker. This is how OneDrive, Dropbox, iCloud Files and Nextcloud
  work today: export straight into those apps, restore by picking the
  file from them (Android SAF / iOS Files). Native Dropbox/OneDrive
  SDKs are roadmap items — they would need a Dropbox app key /
  Microsoft app registration from whoever publishes the build.
- **Google Drive (in-app, encrypted)** — connect in Settings;
  backups are encrypted on-device with your per-user private key
  (same key as the Sia/S3 backup) before upload to the hidden
  `appDataFolder` with the least-privilege `drive.appdata` scope,
  so the app can only see its own backup files and Drive only sees
  ciphertext. Restore needs your key file; old unencrypted Drive
  backups still restore. Automatic backup can be Off, Daily (on
  app start when the last backup is over a day old) or On change
  (debounced after data changes). Your backups stay in your Drive.
- **Cloud account backup** — restore points stored with your optional
  Supabase account (newest 10 kept).

Restore always validates the checksum, shows a summary preview, and
offers **Merge** (recommended) or **Replace**, with a pre-restore
safety snapshot and Undo. A backup contains your notes and progress —
keep export files somewhere private. Because everything is open
source, you can move between devices, installs and self-hosted
backends freely.

### Google Drive setup (developer / self-hoster)

Live Drive sign-in needs your own Google Cloud OAuth setup — it is
not bundled, and no secrets belong in this repo. Until it is done,
Connect in the app fails with a setup message and nothing is
uploaded. Exact steps (project, Drive API, consent screen + test
users, Android OAuth client for package
`app.openquran.open_quran_habit` with the debug SHA-1 first and the
release SHA-1 later, how to get each SHA-1, and why CI debug APKs
cannot sign in): **[docs/GOOGLE_DRIVE_SETUP.md](docs/GOOGLE_DRIVE_SETUP.md)**.

## Roadmap

1. **Native Dropbox / OneDrive sync** — optional SDK integrations
   (needs publisher-registered app keys); file export/import already
   covers both today.
2. **Offline downloads** — full offline Quran DB, downloadable recitations
   with ayah-timing highlight, bulk mushaf page download.
3. **Home-screen widget + launcher badges**, exact-alarm reminders with
   boot reschedule.
4. **Share-verse image cards**, tafsir, word-by-word.
5. **Play Store release** — own name/icon/screenshots, release signing,
   privacy policy (no ads, no tracking, local-first data).

## Contributing

Issues and pull requests welcome. Please keep core reading features free
of ads/paywalls, and respect translation/image licences.
