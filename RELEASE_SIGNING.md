# Release Signing & iOS Notes (`RELEASE_SIGNING.md`)

## 1. Create ONE Android Release Keystore (Outside the Repo)

Android requires every update of your app to be signed with the **exact same release key**. Never store this file inside `C:\Projects\medai_records` or commit it to Git!

Run this **once** in PowerShell (you will choose your own private password):

```powershell
mkdir C:\Keys
keytool -genkey -v -keystore C:\Keys\medicare-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias medicare
```

> If `keytool` is not found, use the one bundled with Android Studio:
> `"C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe"`

## 2. Connect It via `android/key.properties` (Git-Ignored)

Create `C:\Projects\medai_records\android\key.properties` (already ignored by `.gitignore`):

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=medicare
storeFile=C:/Keys/medicare-release.jks
```

Our [android/app/build.gradle.kts](android/app/build.gradle.kts) automatically detects `android/key.properties`:
- **When present:** signs release APKs with your real release key.
- **When absent** (e.g., on GitHub CI without secrets): safely falls back to debug signing so CI builds still succeed.

Build a signed release APK anytime with:
```powershell
flutter build apk --release
```

## 3. How to Back Up Your Release Key (Important!)

If you lose `medicare-release.jks` or its password, **you cannot publish updates that install over the old app** — users would have to uninstall and reinstall.

Simple 3-2-1 backup plan:
1. Copy `C:\Keys\medicare-release.jks` to an **offline USB flash drive**.
2. Keep a second encrypted copy in your private cloud backup (e.g., password-protected ZIP in Google Drive/OneDrive — **never** on GitHub!).
3. Save the `storePassword`, `keyPassword`, and `keyAlias` in a password manager (e.g., Bitwarden / Google Password Manager).

## 4. What Still Needs a Mac for iOS

Our GitHub Actions macOS job (`flutter build ios --no-codesign`) checks that the Dart/iOS code compiles and `ios/Runner/Info.plist` now has the `MediCare` display name and file/camera/photo permissions.

To test on a **real iPhone** or publish to the **App Store**, you still need:
1. A **Mac** with **Xcode** installed (to sign the app and install via USB or TestFlight).
2. An **Apple Developer Program** account (**\$99/year** for TestFlight/App Store; a free Apple ID only lets you sideload for 7 days at a time).
3. Your own unique iOS **Bundle Identifier** (replace `com.example.medaiRecords`).
