# Ambient Recorder — Flutter + Kotlin Android starter

A consent-based personal ambient audio recorder starter project. Flutter provides the UI; a native Kotlin Android foreground service captures microphone audio. The service keeps a persistent notification and a Stop action.

## Features in this starter
- Flutter dashboard with 8/10-hour session selection.
- User-initiated microphone recording.
- Android microphone foreground service and persistent notification.
- M4A/AAC mono recording, nominal 10-minute file rotation.
- Local recording listing.
- Manual Microsoft Graph upload screen using a temporary delegated access token.
- Local files are retained after upload.

## Important limitations (read before use)
1. The Kotlin capture implementation currently rotates `MediaRecorder` every 10 minutes. Restarting the recorder may create a brief boundary gap. It is not a sample-accurate gapless segmented encoder. For strict gapless files, implement continuous `AudioRecord` capture + `MediaCodec` AAC encoder + `MediaMuxer` segment rollover.
2. OneDrive OAuth sign-in is not integrated. The upload screen accepts a short-lived Microsoft Graph delegated access token for development only. Do not hard-code, commit, or share tokens. Implement MSAL or authorization-code-with-PKCE before production.
3. Upload currently runs when manually requested from the foreground UI. WorkManager/background upload queue and automatic per-segment upload are not wired in this starter.
4. Test on the actual phone. OEM battery management, Android version, microphone interruptions, calls, low storage, and permission revocation can stop recording. This is not a guaranteed 10-hour unattended recorder.
5. Use only where you have the right to record and all required people have consented. Android's microphone indicator and persistent notification remain visible. This app does not hide recording.

## Build using VS Code (Android Studio IDE not required)
Install:
- Flutter SDK and add `flutter/bin` to PATH.
- VS Code extensions: Flutter and Dart.
- Android SDK command-line tools and platform-tools.
- JDK 17 (or the version required by the Gradle plugin Flutter generates).

Then in a terminal:
```bash
flutter doctor
```
Create the standard Flutter Android wrapper if needed:
```bash
flutter create --platforms=android .
```
If you run that command after extracting, preserve/restore the supplied `android/app/src/main/AndroidManifest.xml` and Kotlin files if Flutter overwrites them. The package namespace/applicationId must match `com.example.ambient_recorder`.

Then:
```bash
flutter pub get
flutter run
```
Build a debug APK:
```bash
flutter build apk --debug
```
Output:
`build/app/outputs/flutter-apk/app-debug.apk`

## Android setup
The supplied manifest declares RECORD_AUDIO, FOREGROUND_SERVICE, FOREGROUND_SERVICE_MICROPHONE, POST_NOTIFICATIONS, WAKE_LOCK, and INTERNET. On Android 13+, notification permission is runtime-controlled. Microphone permission is requested at runtime. Start the service only while the app is visible, as required by Android's microphone foreground-service restrictions.

## OneDrive / Microsoft Graph
The upload UI expects a delegated Graph access token with appropriate file permissions. For a production implementation:
- Register a public-client/mobile app in Microsoft Entra.
- Configure Android package name and signing certificate hash.
- Use MSAL for Android or a supported Flutter MSAL integration to obtain tokens interactively.
- Prefer `Files.ReadWrite.AppFolder` (app folder) where it meets the use case.
- Use Graph upload sessions for files larger than simple-upload limits.
- Persist upload jobs, retry with exponential backoff, and delete local files only after server-confirmed upload if the user enables that policy.
- Never paste an access token into source code or commit it.

The Graph upload URL in this starter targets the app's OneDrive `approot` and a subfolder. Verify folder creation and permissions in your tenant before relying on it.

## Project status
This is source code, not a prebuilt APK. It has not been compiled or validated on a physical Android device in this environment. Run `flutter analyze` and build/test on your machine before use.
