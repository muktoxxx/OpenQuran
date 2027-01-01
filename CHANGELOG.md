# Changelog

All notable changes to OpenQuran Habit.

## [1.0.17] — 2027-01-01 · Bolder Arabic font

- Arabic text now uses the DigitalKhatt IndoPak font — bolder
  Indo-Pak letterforms that are easier to read. Scheherazade New
  stays bundled as a fallback for the small Uthmani marks the new
  font does not include, so every mark still shows. The Quran text
  itself is unchanged, ayah for ayah.

## [1.0.16] — 2026-12-29 · Data-integrity fixes

- Continue never moves backwards: opening an earlier surah, search
  result or bookmark in regular reading and leaving no longer
  rewinds your saved place. Only advancing past it, setting a
  starting point, or "Continue from here" moves the place.
- Offline reading opens without waiting for the network: bundled
  Arabic and Bengali no longer wait for the transliteration
  download. Transliteration fills in when it arrives, comes from
  cache when available, and is not fetched at all when switched
  off. A translation that is not bundled and not yet cached still
  needs a connection the first time.
- Reading time counts only while the reader or Mushaf page is
  actually on screen and the app is in the foreground.
- Safer data handling: a corrupt saved document is quarantined
  instead of silently wiped, restoring a backup validates
  everything before applying anything (a bad backup changes
  nothing), and merging an older backup never rewinds your place.

## [1.0.15] — 2026-12-27 · Verse count fix

- Verse counting fixed: I'm Done and Next surah no longer count
  ayahs before where you started reading in that surah. The ayah
  you finish on still counts when you tap I'm Done or Next surah.
  Re-reading an ayah on a new day counts toward that day's goal,
  week and hasanat again, while your total verses read still
  counts each ayah once.

## [1.0.14] — 2026-12-26 · One-ayah reader, readable Arabic

- Reading is now one ayah at a time on a card, with Previous,
  I'm Done and Next. Continue reopens exactly at the ayah you
  reached: the place only moves forward when you advance, and
  going back to re-read never moves it backwards.
- Arabic now uses the bundled Scheherazade New font, designed for
  Quran text with clear, separated diacritics, instead of the
  hard-to-read system font.
- New dua card in Explore: a short daily dua for your mother,
  asking Allah to bless her life, with transliteration, Bengali
  and English meaning, why it matters, and when to say it.

## [1.0.13] — 2026-12-26 · Dua, resume fix, new look

- Continue now resumes at the furthest ayah you reached, and ayahs
  up to it count as read immediately, instead of reopening several
  ayahs back.
- New dua card in Explore: the dua between the two prostrations,
  with transliteration, Bengali and English meaning, why it matters,
  when to say it, and its source.
- New black, purple and mint look with a gradient goal card, week
  circles, outlined stat tiles and a five-tab phone bar.

## [1.0.12] — 2026-12-18 · Reading position

- Regular reading now saves your place automatically as you scroll,
  when you leave the reader, and when the app is backgrounded.
  Continue reopens at that ayah, and ayahs you read past count
  toward your progress. Free reading still changes nothing.
- New "Set my starting point" on Home, in Read, and in Settings:
  pick the surah and ayah you reached in another app and continue
  from there, optionally counting the ayahs before it as read.

## [1.0.11] — 2026-12-17 · Reminder reliability

- Fixed a crash that could occur after restarting the device or updating
  the app when a daily reading reminder was scheduled. Reminders now
  restore reliably after a restart, with no need to set them up again.

## [1.0.10] — 2026-12-17 · Design polish

- A calmer, more consistent design across the app, built around the
  Mihrab Book identity: deep emerald, brass, and warm ivory in both
  light and dark themes.
- The translation is larger and easier to read, and the reading text
  size setting now scales Arabic and translation together.
- Each ayah card keeps Listen, Mark read, and Save in reach, with
  notes, sharing, and collections in one menu.
- Tablet screens use a proper side navigation and reading column
  instead of a stretched phone layout.
- Loading, empty, and error screens now explain what happened and
  what to do next, including a retry for the verse of the day.

## [1.0.9] — 2026-12-16 · In-app updates

- Settings now checks for new versions and can download and install an
  update inside the app, with progress shown while it downloads.

## [1.0.8] — 2026-12-16 · Google Drive backup status

- The Google Drive section now shows when the last backup and the last
  restore happened on this device, so it is easy to confirm your data
  is protected and up to date.

## [1.0.7] — 2026-12-16 · Maintenance

- Release notes cleanup.

## [1.0.6] — 2026-12-16 · Android release build

- Android release builds are signed for consistent in-place updates.

## [1.0.5] — 2026-12-16 · Encrypted Google Drive backup

- Encrypted backup to Google Drive, with restore preview and merge/replace
  options.

## [1.0.3] — 2026-12-16 · Bookmarks and integrations

- Bookmarks for ayahs, surahs, and mushaf pages, with collections, notes,
  search, and quick navigation.
- Optional one-way reading sync to OmniCore.
- Encrypted backup export.

## [1.0.2] — 2026-12-16 · New identity

- New Mihrab Book logo.
- Free reading mode that does not affect regular reading progress.
