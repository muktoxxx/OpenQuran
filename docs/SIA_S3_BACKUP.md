# Encrypted backup to Sia / S3 (per-user private keys)

OpenQuran can upload backups encrypted on-device to Sia through an
S3-compatible gateway, or to any S3-compatible storage. Configure it
in **Settings → Encrypted backup (Sia / S3)**.

## Honest limits

- There is **no Dart/Flutter SDK for Sia** (SDKs exist for
  Rust/Go/Python/JS/Swift), so the app cannot talk to Sia natively,
  and the hosted Sia Storage app's free space is **not** directly
  usable from OpenQuran.
- The supported route is Sia's self-hosted **s3d** S3 gateway (or
  any other S3-compatible endpoint): you provide endpoint, bucket,
  region, access key, secret key and a prefix. The client is a
  small path-style SigV4 S3 client (PUT/GET/LIST), no AWS SDK.
- Upload/restore is manual (no background auto-backup to S3 yet).

## Per-user private keys (multi-user ready)

- Each user/device **generates its own random 256-bit key**
  (ChaCha20-Poly1305). The key is shown once, exportable as a key
  file, and stored only in that device's app storage if kept there.
- The key is **never shared and never sent to the server**, and is
  never included in a backup. Uploaded objects are ciphertext plus
  a non-secret `key_id` fingerprint (first 16 hex chars of
  SHA-256(key)) so the app can warn early when you try to restore
  with the wrong key.
- The storage operator — and anyone who obtains the bucket — sees
  only ciphertext, object names, sizes and timestamps. Header
  fields are bound as AEAD associated data; tampering fails
  decryption.
- **Restore requires your own key** (key file, pasted key, or the
  key saved on the device). There is no recovery: lose the key and
  the encrypted backups are gone. Keep the key file separate from
  the backups themselves.
- Personal use now, others later: give each user their **own bucket
  or prefix** (e.g. `openquran/<username>/`), **their own S3 access
  keys** scoped to that prefix, and **their own encryption key**.
  Nothing in the format or client assumes a single user; one user's
  key cannot decrypt another's backups.

## Formats

Encrypted object (`*.enc.json`), plaintext is the normal versioned
backup document (see `lib/backup.dart`):

```json
{
  "schema": "openquran.encrypted-backup",
  "version": 1,
  "cipher": "chacha20-poly1305",
  "key_id": "9f3ac21b…",
  "created_at": "2026-12-16T19:30:00.000Z",
  "nonce": "<base64, fresh per backup>",
  "ciphertext": "<base64, includes Poly1305 tag>"
}
```

Key file (`openquran-backup-key-<key_id>.json`) — private, keep safe:

```json
{
  "schema": "openquran.backup-key",
  "version": 1,
  "key_id": "9f3ac21b…",
  "key": "<base64 32-byte key>",
  "created_at": "…",
  "warning": "…"
}
```

The same encrypted envelope can also be exported/restored as a local
file without any server, which is a good way to test your key before
relying on remote storage.
