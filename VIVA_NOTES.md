# MediCare (`medai_records`) — Viva Notes

Simple English notes with short **Roman Urdu** summaries so you can explain every design decision confidently in your viva.

---

## 1. Project Overview

**MediCare** is an AI-assisted medical records mobile app built with **Flutter 3.47.4** and **Supabase**.
- **Patients** upload PDF medical reports, view automatically extracted health readings and trend charts, export backups, and share read-only access with a doctor using a temporary token (1 or 2 hours).
- **Doctors** enter the patient's 6-character token to view that patient's reports and trends in read-only mode until the timer runs out or the patient revokes access.

> **Roman Urdu:** MediCare ek Flutter + Supabase app hai jahan patient apne medical PDF reports upload karta hai, health trends dekhta hai, aur time-limited token ke zariye doctor ko sirf read-only access deta hai.

---

## 2. Clean Architecture Diagram

We used the **Repository Pattern** with **`Provider`** for Dependency Injection (DI). Screens never talk to Supabase or SQLite directly — they only call abstract repository interfaces.

```mermaid
flowchart TD
    UI["Screens & Widgets (UI)<br/>Login, Home, Reports, Review, Doctors, DoctorHome, Profile"]
    DI["MultiProvider (main.dart)<br/>Dependency Injection"]
    REPO["Abstract Repositories<br/>Auth | Report | Reading | Token | Doctor"]
    SB["Supabase Repositories (ACTIVE)<br/>Auth + Postgres RLS + RPC + Private Storage"]
    SQ["SQLite Repositories (LEGACY FALLBACK)<br/>DbHelper + PBKDF2-HMAC-SHA256"]
    SEC["Local Security & Offline Layer<br/>AES-256-GCM Encrypted PDF Cache + flutter_secure_storage<br/>Offline JSON Cache (wiped on logout)"]
    AI["On-Device AI Pipeline (100% Free & Offline)<br/>PDF Text + ML Kit OCR + Weighted Classifier + Regex Extractor"]
    CLOUD[("Supabase Cloud<br/>Auth | Postgres | Private Bucket 'reports'")]

    UI --> DI
    DI --> REPO
    REPO --> SB
    REPO -. "Swappable for tests / offline" .-> SQ
    SB --> CLOUD
    SB --> SEC
    UI --> AI
```

**Why this matters in a viva:**
- When we upgraded from local SQLite (Phase 1) to cloud Supabase (Phase 2), we swapped implementations in **one file (`lib/main.dart`)** instead of rewriting every screen.
- In automated tests (Phase 5), we plug in **mocks (`mocktail`)** and **in-memory fakes** cleanly without touching any real database.

> **Roman Urdu:** UI screens seedha database ko call nahi kartin — woh abstract repositories use karti hain. Is se Phase 2 mein SQLite se Supabase par shift karna aur Phase 5 mein fake repositories se testing karna bohat aasan ho gaya.

---

## 3. Core Pipelines

### A. Report Upload & Hybrid AI Pipeline (Phase 4 + Optional Gemini)

```mermaid
flowchart LR
    A["Pick PDF<br/>(file_picker)"] --> B["Direct Text Extraction<br/>(syncfusion_flutter_pdf)"]
    B --> C{"At least 30<br/>characters?"}
    C -- Yes --> R["Strip PII<br/>(name, phone, CNIC, email)"]
    C -- No (Scanned PDF) --> D["Render up to 3 Pages (pdfx)<br/>+ On-Device OCR (ML Kit)"]
    D --> R
    R --> T{"Online AI ON<br/>& Internet OK?"}
    T -- Yes --> G["Supabase Edge Function<br/>classify-report<br/>(GEMINI_API_KEY secret)"]
    G --> V{"Valid JSON<br/>before 6s timeout?"}
    V -- Yes --> H["Review Screen<br/>(Category + Confidence + 1-line Reason)"]
    T -- No --> K["Offline Weighted Keyword<br/>Classifier (Fallback)"]
    V -- No --> K
    K --> H
    H --> I["Upload PDF to Private Bucket<br/>+ Save Metadata & Readings"]
```

- **Why `GEMINI_API_KEY` lives on the server (Supabase Secrets):** Anyone can decompile an Android APK and steal keys inside `lib/`. By calling Gemini from a **Supabase Edge Function** (`supabase/functions/classify-report/index.ts`), the key never leaves the server, and only logged-in users can call the function.
- **Fallback design:** The weighted-keyword classifier always runs as a safety net. If the user turns off **"Use AI classification (online)"**, has no internet, hits Gemini's free-tier rate limit (HTTP 429), times out (>6s), or receives invalid JSON, the app silently falls back to offline keywords.
- **Model & cost:** Uses **`gemini-3.5-flash-lite`** (configurable via `GEMINI_MODEL` secret) with structured JSON schema output and low temperature (`0.1`). **\$0.00 on the free tier** (subject to RPM/RPD limits); paid backup rate is ~\$0.30/1M input and \$2.50/1M output tokens (~**\$0.0004 per 1-page report**).
- **Never saves extracted values silently:** The user can always override the category, fix OCR typos, or uncheck readings before saving.

> **Roman Urdu:** Gemini API key APK mein nahi rakhi jaati kyunki APK decompile ho sakti hai — is liye key Supabase Edge Function secrets mein hai. App pehle naam/phone/CNIC hata kar text bhejti hai, aur agar internet na ho, toggle OFF ho, timeout ho ya invalid JSON aaye to foran offline keyword classifier par fallback kar jati hai.

### B. Secure Token Sharing Pipeline (Phases 2 & 3)

```mermaid
sequenceDiagram
    participant P as Patient App
    participant DB as Supabase Postgres (now())
    participant D as Doctor App

    P->>DB: RPC create_access_token(doctor_id, hours)
    Note over DB: Generates 6-char code,<br/>stores ONLY SHA-256 hash,<br/>computes expires_at = now() + hours
    DB-->>P: Returns plaintext code ONCE + remaining_seconds
    P->>D: Patient shares code (WhatsApp / verbally)
    D->>DB: RPC redeem_access_token(code)
    Note over DB: Checks 5-attempt lockout (10 min)<br/>Checks hash, doctor_id, revoked=false, expires_at > now()
    DB-->>D: Returns grant + server remaining_seconds
    loop Every 5 seconds
        D->>DB: RPC check_token_status(token_id)
        DB-->>D: active + authoritative remaining_seconds
    end
    P->>DB: RPC revoke_access_token(token_id)
    D->>DB: check_token_status() -> active = false
    Note over D: Doctor screen closes automatically!
```

> **Roman Urdu:** Token ka time phone ki clock se nahi balke **server ki clock (`now()`)** se check hota hai. Database mein sirf token ka **SHA-256 hash** save hota hai, aur **5 ghalat tries ke baad 10 minute lock** lag jata hai.

### C. Health Analytics Pipeline

```mermaid
flowchart LR
    R["Confirmed Readings<br/>(from PDF or Manual Entry)"] --> DB[("Postgres readings table<br/>(Protected by RLS)")]
    DB --> UI["TrendChart (CustomPaint)<br/>with green normal range band"]
    DB --> AI["analyzeReadings()<br/>Status: Low / Normal / Slightly high / High<br/>+ % change trend since first reading"]
```

### D. CI/CD Pipeline (GitHub Actions — `.github/workflows/ci.yml`)

```mermaid
flowchart LR
    PUSH["git push / PR"] --> LIN["Linux Job<br/>flutter pub get<br/>flutter analyze<br/>flutter test (51 tests)"]
    LIN --> IOS["macOS Job<br/>flutter build ios --no-codesign"]
    TAG["git tag v*"] --> LIN
    LIN --> APK["Android Release Job<br/>flutter build apk --release<br/>Upload APK Artifact"]
```

> **Roman Urdu:** Har `git push` par GitHub Actions khud analyze, tests aur iOS compile check chalata hai. Jab version tag (`v1.0.0`) push karte hain to release APK artifact bhi automatically build ho jata hai.

---

## 4. How All 8 Original Limitations Were Solved

| # | Original Limitation | How We Solved It | Key Files | Roman Urdu Summary |
|---|---|---|---|---|
| **1** | **Local-only storage** (patient & doctor had to share one phone) | Migrated to **Supabase** (Auth, Postgres with Row Level Security, private Storage bucket). Patient on Phone A and Doctor on Phone B work together in real time. | `supabase/schema.sql`, `lib/repositories/supabase/*` | Ab data cloud (Supabase) par hai, is liye patient aur doctor alag phones par use kar sakte hain. |
| **2** | **Fake "AI" read only the file name** | Replaced with **real on-device PDF text extraction** (`syncfusion_flutter_pdf`) + **OCR fallback** (`pdfx` + `google_mlkit_text_recognition`) + **weighted phrase scoring** with confidence % (file name is only a weak `1.0` hint). | `lib/utils/pdf_text_extractor.dart`, `lib/utils/report_classifier.dart` | Ab app PDF ke andar ka asli text parhti hai (aur scanned PDF par OCR chalati hai), sirf filename nahi. |
| **3** | **Readings entered only by hand** | Added **regex extractor** tied to test names & units (`bpm`, `mmHg`, `mg/dL`, `%` HbA1c, and dates) + mandatory **`ReportReviewScreen`** so values are never saved silently. | `lib/utils/reading_extractor.dart`, `lib/screens/report_review_screen.dart` | App PDF se Heart Rate, BP, Sugar aur Date khud nikal leti hai aur user se edit/confirm karwati hai. |
| **4** | **Weak security** (unsalted SHA-256, unencrypted files) | Active backend uses **Supabase Auth (bcrypt)** + **Postgres RLS** + **60-second signed URLs** + **AES-256-GCM encrypted local PDF cache** (key in `flutter_secure_storage`) + **temp file wipe on start/logout** + **zero sensitive logs**. Legacy SQLite fallback upgraded to **salted PBKDF2-HMAC-SHA256** (100,000 iterations). | `lib/utils/encrypted_file_cache.dart`, `lib/utils/password_hasher.dart`, `SECURITY.md` | Passwords Supabase manage karta hai, local PDFs AES-256-GCM se encrypted hain, aur key Android Keystore mein safe hai. |
| **5** | **Token expiry used the phone's clock** | Moved token creation, hashing, expiry, and attempt lockouts to **Postgres RPC functions using server `now()`**. App displays countdown from server `remaining_seconds` and resyncs every 5s. **5 wrong tries → 10-min lock.** | `supabase/schema.sql`, `lib/repositories/supabase/supabase_token_repository.dart`, `lib/screens/patient_records_screen.dart` | Phone ki clock change karke access nahi barhaya ja sakta — expiry server check karta hai. |
| **6** | **No backup** | Cloud storage survives phone uninstall. Added **Export my data (ZIP)** (contains `profile.json`, `readings.json`, `reports.json`, and all PDFs) + **Delete my account and data** in Profile. | `lib/utils/data_export.dart`, `lib/screens/profile_screen.dart` | Data cloud mein safe hai aur patient Profile se poora ZIP backup export ya account delete kar sakta hai. |
| **7** | **No automated tests** | Added **51 passing automated tests** across 10 test files: unit tests (classifier, extractor, insights, doctor matching, token format, PBKDF2, validators, network errors, AES-GCM encryption/tamper test), widget tests (Login + DoctorHome), and 1 full end-to-end flow test with fake repositories. | `test/*.dart` | 51 automated tests hain jo logic, login/token screens, aur full patient-to-doctor flow verify karte hain. |
| **8** | **Only tested on Android** | Audited all code to be cross-platform, guarded ML Kit OCR to Android/iOS, added iOS permissions + `MediCare` display name in `Info.plist`, and added a **macOS GitHub Actions job** running `flutter build ios --no-codesign`. | `ios/Runner/Info.plist`, `.github/workflows/ci.yml` | Code Android-only nahi hai; iOS permissions aur macOS build check CI mein add kar diye hain. |

---

## 5. Honest List: What Remains Unsolved (Future Work)

Examiners respect honesty about limitations! Mention these clearly if asked *"What would you improve next?"*:

1. **Physical device testing of Phases 2–5 pending:** Unit/widget/integration tests (51/51) pass, and `flutter analyze` has 0 errors/warnings, **but** live end-to-end testing on two Android phones with USB debugging is still to be completed.
2. **Real iPhone testing & App Store release:** Requires a **Mac with Xcode** and an **Apple Developer Program account (\$99/year)**.
3. **External PDF viewer temporary file:** Passing a PDF to Android's external PDF viewer app (`open_filex`) requires creating a brief decrypted temporary file (wiped on startup, after export, and on logout). An in-app encrypted PDF viewer would close this small gap.
4. **Not zero-knowledge End-to-End Encrypted (E2EE):** Data is encrypted in transit (HTTPS) and at rest, but Supabase still mediates signed URLs. True E2EE would require client-side public/private key exchange.
5. **Screenshots & screen recording are not blocked** on the doctor's read-only screen.
6. **Offline JSON metadata cache is unencrypted** (report titles/readings in app-private storage, deleted on logout).
7. **No 2FA/MFA or biometric app lock** yet (email + password only).
8. **Regex-based extraction can miss unusual lab formats** (multi-column tables, handwritten notes, or HbA1c-only charts — that's why the review/confirmation screen is mandatory!).
9. **Online AI privacy trade-off on the free tier:** When **"Use AI classification (online)"** is **ON**, redacted report text leaves the phone and is processed by Google Gemini. On Gemini's **free tier**, Google may use submitted data to improve its products. Regex redaction removes common identifiers (name, phone, CNIC, email) but may miss unusual formats — turning the toggle **OFF** keeps classification 100% on-device.
10. **ZIP data backups are unencrypted** — users must store exported ZIP files safely.
11. **Insights are still rule-based thresholds** (not a trained ML diagnostic model) and are strictly informational — not medical advice.

---

## 6. Quick Viva Q&A Cheat Sheet

- **Q: Why Supabase instead of Firebase?**
  - **A:** Supabase's free tier includes **Auth, Postgres DB, private File Storage, and server SQL RPCs**. Firebase Cloud Storage and Cloud Functions require a billing plan (Blaze) on new projects. Also, relational SQL tables + Row Level Security (RLS) match medical records naturally.
- **Q: How do you stop a doctor from reading another patient's reports?**
  - **A:** **Postgres Row Level Security (RLS)** on the server — not just UI hiding! Even if someone extracts the URL or calls the API directly, `has_active_token(patient_id, auth.uid())` blocks access unless they hold an active, unexpired, unrevoked token issued specifically to them.
- **Q: What if the patient's file is named `heart.pdf` but contains sugar test results?**
  - **A:** Our weighted classifier gives the **filename only weight `1.0`**, while clinical terms inside the real text (`HbA1c`, `fasting glucose`) score `5.0+`. So the real PDF text overrides the misleading filename!
- **Q: Why didn't you put a paid OpenAI/Gemini API key inside the Flutter app?**
  - **A:** API keys inside a mobile app can be extracted by anyone who decompiles the APK. Keeping extraction/classification on-device avoids key leaks and API costs completely. (If an LLM is added later, it must live behind a server-side Supabase Edge Function.)
- **Q: Why AES-256-GCM instead of plain AES-CBC?**
  - **A:** AES-GCM provides **both encryption AND tamper detection** (via its 16-byte authentication tag). If a single bit of a cached PDF is modified on disk, decryption throws an error immediately (proven in `test/encrypted_file_cache_test.dart`).
- **Q: What packages did you check for licenses?**
  - **A:** `syncfusion_flutter_pdf` (free Community License for students/small devs), `pdfx` (MIT), `google_mlkit_text_recognition` (Apache 2.0), `cryptography` (Apache 2.0), `provider` (MIT).
