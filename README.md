# Deep Fitness

Flutter gym coaching and member app powered by Firebase — supporting **Android**, **iOS**, and a **Flutter Web** staff/admin dashboard from one codebase.

## Architecture

There is no custom API server. The app reads and writes Cloud Firestore directly with security rules as the access control, while Firebase Cloud Functions handle privileged operations (member provisioning, ERP sync, push notifications, booking transactions, stats/leaderboards, and scheduled jobs).

```
lib/
  main.dart              # Bootstrap, Firebase init, theme, router
  app/                   # router.dart, theme, colors, v2_theme.dart
  core/
    models/              # Shared Firestore models & converters
    repositories/        # Base repository, pagination, typed failures
    services/            # Auth, messaging, analytics, connectivity
    widgets/             # Shared UI chrome, logo, v2 UI kit
  features/              # auth, home, splash, workout_plan, workout_report,
                         # group_classes, events, notifications, profile, progress, info
  admin/                 # Flutter Web staff/admin dashboard
functions/               # Firebase Cloud Functions (TypeScript)
firestore.rules          # Firestore security rules
storage.rules            # Firebase Storage security rules
firestore.indexes.json   # Composite Firestore indexes
.github/workflows/       # GitHub Actions CI/CD (Android .aab/.apk, Web, Functions, Rules)
codemagic.yaml           # Codemagic CI/CD for iOS TestFlight / App Store
docs/ios-setup.md        # Detailed iOS & Mac setup notes
```

### Key Features
- **Member App (Android & iOS)**: Admin/ERP-provisioned sign-in, Home dashboard with QR gym check-in (`erpMemberId`), assigned workout plans with sequential day/week unlock, workout logging & reports, group class booking, events RSVP, progress tracking (weight, photos, personal bests, badges, leaderboard), and push notifications.
- **Admin Web Dashboard (`/admin`)**: Staff/admin-only Flutter Web portal for managing members, workout templates & assignments, exercises, group classes, events, announcements, and home banners.
- **ERP Integration**: `syncErpMember` HTTP Cloud Function provisions app accounts when members are added in the ERP portal (`x-erp-sync-secret`).

---

## Local Setup

1. Install the **Flutter SDK** (`3.50.1` in CI) and run `flutter doctor`.
2. Install dependencies:
   ```bash
   flutter pub get
   ```
3. Firebase configuration is already wired in `lib/firebase_options.dart` and `android/app/google-services.json`. If reconfiguring for a new Firebase project, install the FlutterFire CLI and run `flutterfire configure`.
4. (Optional) Cloud Functions local setup:
   ```bash
   cd functions
   npm ci
   npm run build
   ```
5. Deploy Firestore rules, indexes, and storage rules when changed:
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes,storage
   ```

## Verification

```bash
flutter analyze
flutter test
```

For Cloud Functions typechecking:
```bash
cd functions
npm ci
npx tsc --noEmit -p tsconfig.json
```

---

## CI/CD Pipeline — Android (`.aab` & `.apk`) and Web

The repository uses **GitHub Actions** ([`.github/workflows/ci.yml`](.github/workflows/ci.yml) and [`.github/workflows/web.yml`](.github/workflows/web.yml)).

### Workflows & Triggers
- **`CI` (`ci.yml`)** — runs on every `push` to `master`, every `pull_request`, and manual `workflow_dispatch`:
  1. **App job (`ubuntu-latest`, Java 17, Flutter 3.50.1)**:
     - Runs `flutter pub get`, `flutter analyze`, and `flutter test`.
     - Decodes the Android upload keystore from GitHub Secrets into `android/key.properties`.
     - Builds the Play Store bundle: `flutter build appbundle --release` (`build/app/outputs/bundle/release/app-release.aab`).
     - Builds the sideloadable APK: `flutter build apk --release` (`build/app/outputs/flutter-apk/app-release.apk`).
     - Verifies the `.aab` certificate with `keytool` and fails if it was signed with `CN=Android Debug`.
     - Uploads two build artifacts (retained for 30 days): **`deepfitness-aab`** and **`deepfitness-apk`**.
  2. **Functions job**: runs `npm ci` and `npx tsc --noEmit -p tsconfig.json` inside `functions/`.
  3. **Security rules job**: runs the Firestore rules tests against the Firebase Emulator.
- **`Dashboard` (`web.yml`)** — runs on `push` to `master` and `workflow_dispatch`:
  - Runs `flutter build web --release` and uploads the **`deepfitness-dashboard`** (`build/web`) artifact.

### Required GitHub Secrets (for Android Release Signing)
Add these secrets in **GitHub → Repository Settings → Secrets and variables → Actions**:

| Secret | Description |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Base64-encoded `.jks` upload keystore (`base64 -w 0 upload-keystore.jks`) |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_PASSWORD` | Key password |
| `ANDROID_KEY_ALIAS` | Key alias inside the keystore |

### Downloading `.aab` / `.apk` from CI
1. Open the **Actions** tab in GitHub and select the latest **CI** workflow run (or click **Run workflow** to trigger one manually).
2. Scroll to **Artifacts** at the bottom of the run summary:
   - Download **`deepfitness-aab`** for Google Play Console upload.
   - Download **`deepfitness-apk`** for direct Android device installation/testing.

### Building `.aab` / `.apk` Locally
1. Place your upload keystore at `android/upload-keystore.jks` and create `android/key.properties` (git-ignored):
   ```properties
   storeFile=../upload-keystore.jks
   storePassword=YOUR_STORE_PASSWORD
   keyPassword=YOUR_KEY_PASSWORD
   keyAlias=YOUR_KEY_ALIAS
   ```
   > **Note:** If `android/key.properties` is missing, `android/app/build.gradle.kts` falls back to debug signing so local `flutter run --release` works, but a debug-signed `.aab` will be rejected by Google Play Console.
2. Run:
   ```bash
   flutter build appbundle --release   # outputs build/app/outputs/bundle/release/app-release.aab
   flutter build apk --release         # outputs build/app/outputs/flutter-apk/app-release.apk
   ```
3. Before each store release, bump `version` in `pubspec.yaml` (e.g. `1.1.3+6` → `1.1.4+7`; the `+buildNumber` must always increase).

---

## Apple App Store Deployment (iOS)

iOS builds and TestFlight uploads are automated via **Codemagic** ([`codemagic.yaml`](codemagic.yaml)), so you can build and ship to TestFlight **without needing a Mac**. See [`docs/ios-setup.md`](docs/ios-setup.md) for additional Mac-specific notes.

### 1. One-Time Apple Developer & Firebase Setup
1. **Apple Developer → Identifiers**: Register App ID **`com.deepfitness.app`** with the **Push Notifications** capability enabled.
2. **Apple Developer → Keys**: Create an **Apple Push Notifications service (APNs)** key (`.p8`), download it, and note the **Key ID** and **Team ID**.
3. **Firebase Console → Project settings → Cloud Messaging → Apple app configuration**: Upload the APNs `.p8` key with your Key ID and Team ID (required so iOS push notifications work).
4. **App Store Connect → Apps**: Create a new iOS app with bundle ID **`com.deepfitness.app`**.
5. **App Store Connect → Users and Access → Integrations → App Store Connect API**: Create an API key with the **App Manager** role, download the `.p8` file, and note the **Issuer ID** and **Key ID**.

### 2. One-Time Codemagic Setup
1. Sign in to [Codemagic](https://codemagic.io/) with GitHub and add this repository.
2. Go to **Team settings → Integrations → Developer Portal**, add the App Store Connect API key from step 5 above, and name the integration **`codemagic`** (this exact name is referenced in `codemagic.yaml`).
3. Ensure an **Apple Distribution** certificate and an **App Store** provisioning profile for `com.deepfitness.app` are configured in Codemagic Code Signing Identities (or fetched from the Developer Portal).

### 3. Build & Upload to TestFlight
You can trigger the **`ios-testflight`** workflow (`mac_mini_m2`, Flutter `3.50.1`, Xcode `latest`) in two ways:
- **By Git tag**: Push a tag matching `ios-v*`:
  ```bash
  git tag ios-v1.1.3
  git push origin ios-v1.1.3
  ```
- **Manually**: Start the **`ios-testflight`** workflow from the Codemagic dashboard UI.

Codemagic automatically runs `flutter pub get`, `pod install --repo-update`, `xcode-project use-profiles`, `flutter test`, builds the signed `.ipa` (`flutter build ipa --release --build-number=$BUILD_NUMBER`), and uploads it directly to **TestFlight**.

### 4. Submit to the App Store
1. In **App Store Connect**, select the uploaded TestFlight build.
2. Complete the store listing, screenshots, App Privacy details (matching `ios/Runner/PrivacyInfo.xcprivacy`), and provide a demo member login for App Review (in-app account deletion is already built in under Profile → Delete account).
3. Submit for **App Review**.
