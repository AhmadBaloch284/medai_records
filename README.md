# MediCare (`medai_records`)

AI-assisted medical records mobile app built with Flutter and Supabase. Patients upload PDF medical reports (sorted into **Heart**, **Blood Pressure**, and **Sugar**), track health readings with trend charts and insights, and share read-only access with doctors via server-verified, time-limited tokens (1 or 2 hours).

## Requirements

- **Flutter:** `3.47.4` (stable)
- **Dart:** `3.13.3`
- **OS:** Windows 11 (development)
- **Test device:** Android phone (Android 14) with USB debugging enabled
- **Backend:** Free Supabase project (Auth, Postgres with RLS, private Storage bucket)

## Setup Steps

1. Open a terminal in the project folder:
   ```powershell
   cd C:\Projects\medai_records
   ```
2. Install packages:
   ```powershell
   flutter pub get
   ```
3. **Configure Supabase (required once):**
   - Create a free project at https://supabase.com.
   - In **Storage**, create a **private** bucket named `reports` (Public = OFF).
   - In **SQL Editor**, run the entire script [supabase/schema.sql](supabase/schema.sql).
   - In **Authentication → Providers → Email**, disable **Confirm email** for easy testing (optional for production).
   - Copy `lib/config/app_config.example.dart` to `lib/config/app_config.dart` (git-ignored) and paste your **Project URL** and **Publishable / anon key**.
   - **NEVER** put your `service_role` key in the Flutter app.
4. Check connected devices:
   ```powershell
   flutter devices
   ```
5. Run the app on your Android phone:
   ```powershell
   flutter run -d <your-device-id>
   ```
6. Check code quality and tests:
   ```powershell
   flutter analyze
   flutter test
   ```

> **Migration note (Phase 2):** Existing local SQLite test data is not migrated to Supabase. After switching to Supabase, create fresh Patient and Doctor accounts in the app — they can now be used on **two separate phones**.

## Important Warnings (Do Not Break the Build)

### 1. Keep `dependency_overrides` in `pubspec.yaml`
Do **not** remove or change the `dependency_overrides` block at the bottom of `pubspec.yaml`:
- `file_picker: 13.4.1`
- `android_file_picker: 2.2.1`
- `file_picker_darwin: 2.5.2`
- `file_picker_linux: 2.0.5`
- `file_picker_platform_interface: 4.3.0`
- `file_picker_web: 4.2.2`
- `windows_file_picker: 2.0.2`

Without these pinned overrides, the build breaks on Flutter 3.47.4.

### 2. Keep Android Config Values
- Do **not** change `ndkVersion = "30.0.16248370"` in `android/app/build.gradle.kts`.
- Do **not** change `android:label="MediCare"` in `android/app/src/main/AndroidManifest.xml`.

### 3. Secrets & Keystores
Never commit API keys, `.env` files, `lib/config/app_config.dart`, service-role keys, `key.properties`, or `.jks`/`.keystore` files to Git. They are already listed in `.gitignore`.

## Windows Build Tips

- **Run only ONE Gradle build at a time.** Two simultaneous builds (for example, running `flutter run` in one terminal and `flutter build apk` in another) lock each other's Gradle cache on Windows and fail.
- Always target your physical phone explicitly:
  ```powershell
  flutter run -d <your-device-id>
  ```
- If a Gradle build gets stuck or locked:
  ```powershell
  cd android
  .\gradlew --stop
  cd ..
  flutter clean
  flutter pub get
  ```
- Run `flutter analyze` and `flutter test` after every change to catch issues before building for the phone.

## Project Structure (`lib/`)

```text
lib/
├── main.dart                         # Supabase init + MultiProvider + routes
├── config/app_config.example.dart    # Template (copy to git-ignored app_config.dart)
├── theme/app_theme.dart              # Teal theme (AppColors, AppTheme)
├── models/                           # app_user, report, doctor, reading, access_token
├── repositories/
│   ├── *_repository.dart             # Abstract contracts
│   ├── supabase/                     # Active cloud implementations (RLS + RPC)
│   └── sqlite/                       # Legacy local fallback implementations
├── database/db_helper.dart           # Legacy local SQLite database
├── screens/                          # splash, login, home, reports, doctors,
│                                     # doctor_home, patient_records, profile
├── widgets/                          # report_tile, doctor_card, token_sheet,
│                                     # health_trends_card, trend_chart
└── utils/                            # report_actions, report_classifier,
                                      # validators, password_hasher, network_errors,
                                      # offline_cache, data_export
```


## Repository notes

- This repository does not contain the real `lib/config/app_config.dart` (only `app_config.example.dart`); copy the example and add your own Supabase publishable key to run the app.
- Binary assets (launcher images, `gradle-wrapper.jar`) and the CI workflow are not in this snapshot, so a fresh clone may need `flutter create .` / asset regeneration before building.
- The admin doctor-verification work is on a local branch that has not been pushed yet.
