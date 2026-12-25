# MediCare Security Overview (`SECURITY.md`)

This document explains in plain English how MediCare protects patient medical records, which threats are handled, and which threats are **not** handled yet.

## Threats Handled

| Threat | How MediCare Handles It |
|---|---|
| **Weak / leaked passwords** | The active backend (Supabase Auth) handles authentication and password hashing on the server using bcrypt. The app never hashes or stores user passwords. The legacy local SQLite fallback was upgraded from unsalted SHA-256 to **salted PBKDF2-HMAC-SHA256** (100,000 iterations, random 16-byte salt, constant-time comparison). |
| **Unauthorized access to another patient's data** | Postgres **Row Level Security (RLS)** is enforced on the server for `profiles`, `reports`, `readings`, and `storage.objects`. A patient can only read/write their own rows. A doctor can only read a patient's records while holding a valid, unexpired, unrevoked token issued specifically to that doctor. |
| **Publicly exposed PDF files** | PDFs are stored in a **private** Supabase Storage bucket (`reports`), never a public URL. Every download creates a **short-lived signed URL (expires in 60 seconds)**. |
| **Tampering with the phone's clock to extend access** | Token creation, expiry, and remaining seconds are all computed on the Postgres server using `now()`. The app only displays a countdown from server-provided `remaining_seconds` and re-checks the server every 5 seconds. |
| **Guessing / brute-forcing 6-character tokens** | Tokens are stored only as **SHA-256 hashes** on the server (the plaintext code is shown once at creation). After **5 wrong attempts**, the doctor is locked out for **10 minutes** on the server (`token_attempts` table). |
| **Reading cached PDFs directly off the phone's storage** | Cached PDFs are encrypted at rest with **AES-256-GCM** (`cryptography` package), with a random 12-byte nonce per file and a 16-byte GCM authentication tag that detects tampering. The 256-bit key is stored in **`flutter_secure_storage`** (Android Keystore / iOS Keychain), never hardcoded or saved next to the files. |
| **Leftover files after logout or account deletion** | On **logout**, all offline JSON caches, encrypted PDF cache files, and temporary decrypted view files are deleted. On **app startup**, leftover temporary decrypted files from a previous run are wiped. On **account deletion**, cloud files, database rows, cached files, and the encryption key are all removed. |
| **Leaking secrets in Git or app logs** | `lib/config/app_config.dart`, `.env`, and keystores are git-ignored. Only the public Project URL and publishable/anon key are used in the app (never the `service_role` key). The Gemini API key (`GEMINI_API_KEY`) lives **only in Supabase Edge Function Secrets**, never in the Flutter APK. Report text and tokens are never logged. |
| **Accidentally deleting all data** | Data is backed up in Supabase cloud storage (survives uninstall). Patients can also export a ZIP backup (`profile.json`, `readings.json`, `reports.json`, and PDFs) from Profile. |

## Optional Online AI Classification (Gemini)

When **"Use AI classification (online)"** is turned **ON** in Profile:
- The app extracts PDF text **on-device** first, strips obvious identifiers (patient name, labeled name lines, phone numbers, email addresses, and CNIC-like numbers), and sends only the redacted clinical text (up to 4,000 chars) over HTTPS to our authenticated Supabase Edge Function (`classify-report`).
- The Edge Function calls Google Gemini using the server-side `GEMINI_API_KEY` secret and returns only `{ category, confidence, reason }`. Neither the app nor the Edge Function logs report text or personal data.
- **Honest free-tier privacy notice:** On Google Gemini's **free tier**, Google may use submitted text to improve its services. Also, regex redaction reduces risk but cannot guarantee removing 100% of unusual identifiers inside free text.

When **"Use AI classification (online)"** is turned **OFF** (or when offline / timed out / rate-limited):
- **Zero report text leaves the device** for classification. The app uses the built-in offline weighted-keyword classifier automatically.

## Threats NOT Handled (Known Limitations)

Being honest about limitations is important for real-world security:

1. **External PDF viewer requires a temporary plaintext file:** When the user taps a report to open it in Android's external PDF viewer app (`open_filex`), Android requires passing a readable (decrypted) temporary PDF file. That temporary folder is wiped on app startup, after ZIP export, and on logout, but it exists briefly while viewing.
2. **Not end-to-end encrypted (E2EE) against the cloud host:** Files are encrypted in transit (HTTPS/TLS) and encrypted at rest on Supabase servers and on the phone cache, but Supabase holds the storage access needed to serve signed URLs. True zero-knowledge E2EE would require key-exchange between patient and doctor devices.
3. **Screenshots / screen recording:** MediCare does not block a doctor from taking screenshots or photographing the screen while viewing records with a valid token.
4. **Offline JSON metadata is unencrypted:** The small offline cache of report titles, doctor names, and reading numbers (`medicare_cache/*.json`) is plain JSON in app-private storage (though cleared on logout).
5. **No Multi-Factor Authentication (2FA/MFA) yet:** Accounts currently rely on email + password. Adding MFA via Supabase Auth would be a strong future upgrade.
6. **Unlocked/compromised device:** If someone unlocks the patient's phone while the app is logged in, they can access the app like the owner. App lock (PIN/biometric) is not yet implemented.
7. **Token length (6 characters):** A 6-character code from a 32-character alphabet has ~30 bits of entropy. That is safe *only* because of the server-side 5-attempt / 10-minute lockout and 1–2 hour expiry. Using longer tokens or QR codes would increase entropy further.
8. **ZIP backups are unencrypted:** When a patient exports their data as a ZIP file to share or save, it is their responsibility to store that backup safely.
