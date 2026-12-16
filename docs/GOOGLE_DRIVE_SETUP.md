# Google Drive encrypted backup — setup

OpenQuran backs up to the user's own Google Drive **app folder**
(hidden `appDataFolder`, least-privilege scope
`https://www.googleapis.com/auth/drive.appdata`). The app can only
see its own backup files, never the user's other Drive files.

Every upload is **encrypted on the device first** with the user's
per-user private key (ChaCha20-Poly1305 — the same key as the
Sia/S3 encrypted backup, generated/imported in Settings →
Encrypted backup). Drive only stores ciphertext
(`openquran-backup-YYYYMMDD-HHmm.enc.json`). Restore needs the
user's key file; there is no recovery without it. Old unencrypted
Drive backups still restore and are labelled "Old unencrypted
backup" in the picker.

**Sign-in does not work until the steps below are done.** There is
no bundled Google account, client secret, or `google-services.json`
in this repo, and none should ever be committed. Android OAuth
clients are identified by **package name + signing-certificate
SHA-1**, so the setup is tied to how the installed APK was signed.
Until it matches, Connect fails in the app with a "not configured
for this build yet" message and nothing is uploaded.

Package name: `app.openquran.open_quran_habit`
(`android/app/build.gradle.kts`). iOS bundle ID:
`app.openquran.openQuranHabit`.

## 1. Create a Google Cloud project

1. Go to <https://console.cloud.google.com/> and sign in with the
   Google account that will own the app registration (this is the
   developer account — users still back up to their own Drives).
2. Top bar project picker → **New Project**. Name it e.g.
   `OpenQuran`. Create, then make sure that project is selected.

## 2. Enable the Drive API

1. **APIs & Services → Library**.
2. Search **Google Drive API** → **Enable**.
   (Skipping this gives 403 errors after sign-in.)

## 3. OAuth consent screen

1. **APIs & Services → OAuth consent screen** (newer consoles call
   this **Google Auth Platform → Branding / Audience / Data
   access**).
2. User type: **External**. App name `OpenQuran`, your support
   email, and a developer contact email. Save.
3. **Data access / Scopes → Add or remove scopes**: add
   `https://www.googleapis.com/auth/drive.appdata`
   (Google Drive API). This is the only Drive scope the app
   requests. Save.
4. **Audience**: while the app is in **Testing**, only accounts
   listed under **Test users** can sign in — add your own Google
   account (the one whose Drive you will back up to). Anyone else
   gets `access_denied`.
   - Testing mode is fine to start, but Google expires refresh
     tokens for testing apps after about 7 days, so silent
     re-sign-in stops and you will be asked to connect again.
   - **Publish app** (Audience → Publish) removes the test-user
     list and the 7-day expiry. `drive.appdata` is a narrow,
     non-sensitive scope, but Google may still ask for consent
     screen details (privacy policy etc.) before a public release.

## 4. Android OAuth client — debug SHA-1 first

1. Get the SHA-1 of the certificate that signed the APK you will
   actually install (see "Getting a SHA-1" below). For a local
   debug build that is your debug keystore.
2. **APIs & Services → Credentials → Create credentials → OAuth
   client ID**.
3. Application type: **Android**. Name e.g. `OpenQuran Android debug`.
4. Package name: `app.openquran.open_quran_habit`
5. SHA-1 certificate fingerprint: paste the debug SHA-1.
6. Create. There is nothing to download or put in the repo — no
   JSON file, no secret. Google matches the app by package + SHA-1
   at sign-in time. Changes can take a few minutes to propagate.

> **CI debug builds:** a GitHub Actions runner generates a fresh
> debug keystore per run, so a CI-built debug APK has a different
> SHA-1 every time and Drive sign-in will fail with
> `ApiException: 10` (DEVELOPER_ERROR) no matter what you register.
> For Drive sign-in to work on an installed APK, that APK must be
> signed with a certificate whose SHA-1 is registered: a local
> debug build (your `~/.android/debug.keystore`), or a release
> build signed with your own keystore (next section). Registering
> one debug SHA-1 does not cover other machines' debug keys —
> create one Android OAuth client per package + SHA-1 pair.

## 5. Release SHA-1 later

When release signing exists, repeat step 4 with a second Android
OAuth client (e.g. `OpenQuran Android release`), same package,
SHA-1 from your release keystore. Multiple Android clients for the
same package with different SHA-1s coexist fine — keep the debug
one for development.

If you later publish through Google Play with Play App Signing,
Google re-signs the app, so also register the **app signing key**
SHA-1 from Play Console → Release → Setup → App signing (that is
the certificate users' installs actually carry), in addition to
your upload key if you test upload-signed builds.

## Getting a SHA-1

Debug keystore (created by the first local Android build):

```sh
keytool -list -v \
  -keystore ~/.android/debug.keystore \
  -alias androiddebugkey -storepass android -keypass android
# Windows: %USERPROFILE%\.android\debug.keystore
```

Copy the `SHA1:` fingerprint line. Or, from the repo:

```sh
cd android && ./gradlew signingReport   # use the debug variant SHA1
```

Release keystore (your own file, kept out of the repo):

```sh
keytool -list -v -keystore openquran.jks -alias <your-alias>
```

Certificate of an APK file you already have (e.g. to check what a
downloaded build was signed with):

```sh
apksigner verify --print-certs app-release.apk   # Android SDK build-tools
# or: keytool -printcert -jarfile app-release.apk
```

## 6. Test it

1. Install an APK signed with a registered certificate.
2. In the app: Settings → Encrypted backup → **Generate my key**
   (or import an existing key) and save the key file somewhere
   safe, separate from Drive.
3. Settings → Backup & restore → Google Drive → **Connect Google
   Drive**, pick the test-user account, allow the app-data access.
4. **Back up to Drive now**. You should see "Encrypted backup
   uploaded…". The file is in the hidden app folder, so it does
   not appear in My Drive; check Drive → Settings → Manage apps
   to see OpenQuran's stored app data and its size.
5. **Restore from Drive…** lists restore points (newest first,
   encrypted ones marked with a lock); picking one decrypts with
   your key, shows the preview, and offers Merge/Replace with an
   undo snapshot.
6. Optional: set automatic backup to **Daily** (on app start if
   the last backup is over a day old) or **On change** (after data
   changes settle; debounced, at most every 10 minutes).

## iOS (later)

Create an **iOS** OAuth client with bundle ID
`app.openquran.openQuranHabit`, and add the reversed client ID as
a URL scheme in `ios/Runner/Info.plist` (see the `google_sign_in`
package docs). No secret is committed for iOS either.

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `ApiException: 10` / DEVELOPER_ERROR | No Android OAuth client matches this package + the installed APK's signing SHA-1. Register that SHA-1 (step 4); remember CI debug APKs change SHA-1 every build. Wait a few minutes after creating the client. |
| `access_denied` | App is in Testing and this account is not a test user (step 3), or the user declined the scope. |
| 403 after sign-in | Drive API not enabled in the project (step 2), or the `drive.appdata` scope was not added to the consent screen. |
| Signed in last week, now disconnected | Testing-mode refresh tokens expire (~7 days). Reconnect, or publish the app. |
| Restore says wrong/different key | The backup was encrypted with another key (key id is shown). Import the key file that belongs to that backup. |
| Restore says no key on this device | Generate/import your key in Settings → Encrypted backup first. |

## What not to commit

No OAuth client secrets, no `google-services.json`, no keystores
(`*.jks`/`*.keystore`), no backup key files. The Android/iOS OAuth
client IDs themselves are not secrets, but this app does not need
them in code — package + SHA-1 (Android) and bundle ID (iOS) are
the registration.
