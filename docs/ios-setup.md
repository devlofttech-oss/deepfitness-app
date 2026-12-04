# iOS setup

Module 07. The steps below need a Mac with Xcode, an Apple Developer
account and access to the Firebase console. What could be done from the
repository has been; everything here is left.

## Done in the repository

- `ios/Runner/Info.plist` carries the camera and photo library usage
  strings, and `remote-notification` in `UIBackgroundModes`.
- `ios/Runner/Runner.entitlements` (Debug, `development`) and
  `ios/Runner/Runner-Release.entitlements` (Release and Profile,
  `production`) declare `aps-environment`; `CODE_SIGN_ENTITLEMENTS` points
  each build configuration at the right one.
- Deployment target is iOS 15.0, in the Xcode project and in `ios/Podfile`.
- `ios/Runner/PrivacyInfo.xcprivacy` is in the Runner target's resources:
  no tracking, the data types the app collects, and no required-reason
  APIs from the app's own code (the plugins ship their own manifests).
- `codemagic.yaml` builds, signs and uploads to TestFlight without a Mac.
- In-app account deletion (Profile, Delete account), which App Review
  requires of any app with sign-up.

## Building without a Mac (Codemagic)

1. **Apple Developer, Identifiers:** App ID `com.deepfitness.app`, with
   the Push Notifications capability ticked.
2. **Apple Developer, Keys:** create a key with Apple Push Notifications
   service. Download the .p8 (only once possible) and note its Key ID.
   Upload it in the Firebase console, Project settings, Cloud Messaging,
   Apple app configuration, with the Key ID and the Team ID.
3. **App Store Connect, Apps:** a new iOS app for bundle id
   `com.deepfitness.app`.
4. **App Store Connect, Users and Access, Integrations:** an API key with
   the App Manager role. Download the .p8; note the Issuer ID and Key ID.
5. **Codemagic:** sign up with GitHub, add the repository. In Team
   settings, Integrations, Developer Portal, add the API key from step 4
   and name it `deepfitness_asc` (the name `codemagic.yaml` uses).
6. Start the `ios-testflight` workflow. Codemagic creates the signing
   certificate and profile itself, builds, and uploads to TestFlight.
7. In App Store Connect fill in the listing, privacy answers (matching
   `PrivacyInfo.xcprivacy`), the account-deletion URL, a demo login for
   App Review, then submit.

The app reads its Firebase settings from `lib/firebase_options.dart`, so
`GoogleService-Info.plist` is not needed for this build.

## Still to do, on a Mac

1. **`GoogleService-Info.plist`.** Download it from the Firebase console
   (Project settings, the iOS app `com.deepfitness.app`) and save it to
   `ios/Runner/GoogleService-Info.plist`. Then add it to the Runner target
   in Xcode — dropping it in the folder is not enough; it has to be in
   "Copy Bundle Resources" or Firebase will not find it at runtime.

2. **Entitlements on the target.** Done in the project file (see
   above); nothing to do unless Xcode shows a signing warning.

3. **APNs key.** In the Apple Developer portal create an APNs auth key
   (.p8), then upload it in the Firebase console under Project settings,
   Cloud Messaging, with the Key ID and your Team ID. Without this,
   pushes to iOS fail silently — the send succeeds and nothing arrives.

4. **Phone auth reCAPTCHA fallback.** Open the downloaded
   `GoogleService-Info.plist`, copy `REVERSED_CLIENT_ID`, and add it to
   `Info.plist` as a URL scheme:

   ```xml
   <key>CFBundleURLTypes</key>
   <array>
     <dict>
       <key>CFBundleURLSchemes</key>
       <array>
         <string>PASTE_REVERSED_CLIENT_ID_HERE</string>
       </array>
     </dict>
   </array>
   ```

   This is not in the repository because the value is specific to the
   Firebase project and the plist does not exist yet. Phone sign-in on a
   device without silent-push support falls back to a reCAPTCHA in a web
   view, and without the scheme the member never comes back to the app.

5. **Layout check** from iPhone SE through Pro Max, including the notch
   safe areas. Every screen is already inside a `SafeArea`, but this has
   never been run on a device.

6. **Apple sign-in** is only required if another social login is added.
   None is, so nothing to do today.

## Notes

- The Firebase project id is `deepfitess-app`, which is misspelled and
  cannot be renamed. If the project is going to be recreated, do it
  before the APNs key is uploaded, or it has to be done twice.
- `firebase_messaging` needs the iOS deployment target that the current
  Firebase SDK requires. It is 15.0 today; if a later SDK raises it, raise
  `IPHONEOS_DEPLOYMENT_TARGET` in the Xcode project and in `Podfile`.
