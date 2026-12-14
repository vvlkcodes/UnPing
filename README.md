# Unping

### Less noise. More signal.

Unping is an Android notification organizer built with Flutter and native Android code. It keeps a searchable notification history on your device, helps sort notifications by category and priority, and offers optional, user-requested AI reply suggestions.

[![Flutter CI](https://github.com/vvlkcodes/UnPing/actions/workflows/flutter.yml/badge.svg?branch=main)](https://github.com/vvlkcodes/UnPing/actions/workflows/flutter.yml)

**Get Unping:** [Download the Android APK](https://github.com/vvlkcodes/UnPing/raw/refs/heads/main/releases/Unping-v1.0.0.apk) · [Browse all releases](https://github.com/vvlkcodes/UnPing/releases)

> **Android app, distributed by sideloading.** This project is not currently published through Google Play. Review the privacy notes below before granting notification access or enabling a cloud AI provider.

## What it does

- Saves notification titles, available message text, app identity and timestamps in a local SQLite database.
- Organizes saved items into an inbox with search, category and priority filters.
- Shows dashboard counts and notification activity insights.
- Lets you open, dismiss or snooze an item when Android still exposes the original active notification.
- Offers optional Super Reply suggestions through Groq, Google Gemini or OpenRouter, plus offline suggestions.
- Uses Android Keystore to encrypt saved provider API keys on the device.
- Keeps reply generation user-triggered. It does not send replies automatically.

## Download and install on Android

1. On the phone, open [the Unping APK download](https://github.com/vvlkcodes/UnPing/raw/refs/heads/main/releases/Unping-v1.0.0.apk) and save the file.
2. Open the downloaded `Unping-v1.0.0.apk` from Downloads. If Android asks, allow the browser or file manager to install unknown apps, return to the installer, and tap **Install**.
3. Open Unping. To capture notifications, use the in-app prompt or open Android **Settings → Notification access** and enable Unping. Menu wording varies by phone manufacturer and Android version.
4. Return to Unping and review the inbox and privacy information in Settings.

The APK is a single release package containing native libraries for **ARM 32-bit, ARM 64-bit and x86_64** Android devices. Device compatibility still depends on Android version, device configuration and manufacturer software; it cannot be guaranteed for every Android phone. The APK has been installed successfully on the developer's test phone.

### Optional ADB installation from Windows

With USB debugging or wireless debugging enabled and the device connected:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" install -r ".\releases\Unping-v1.0.0.apk"
```

To check the connection first:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" devices -l
```

### Updating or reinstalling

Install a newer APK over the existing app when it has the same signing key. Android rejects updates signed with a different key. Uninstalling first may erase Unping's local notification history and saved settings, so back up anything important before removing the app.

## Privacy and permissions

Notification access is a sensitive Android permission. When enabled, Android can expose notification titles, sender names and message previews to Unping. The app stores captured notification history in app-private local storage and currently keeps up to **250** records. The SQLite database itself is **not encrypted** in this version.

Super Reply is optional. A cloud request happens only after the user chooses a provider and asks for a suggestion; the selected notification text is sent to that provider. Provider API keys are encrypted at rest using Android Keystore, but keys stored in a client app can still be extracted from a rooted or compromised device. Redaction is best-effort and cannot reliably find every name, address or sensitive detail. Do not send confidential, banking or authentication-code content to an AI provider.

Unping does not run AI in the background or send a reply automatically. Inline reply is available only when the source notification provides a compatible Android reply action; otherwise, the app offers copy/open-app fallbacks.

## Build from source

### Requirements

- Flutter SDK with a Dart version satisfying the constraint in [`pubspec.yaml`](pubspec.yaml).
- Android Studio or Android SDK command-line tools.
- Java 17 for the Android Gradle build.
- An Android device or emulator for running the app.

### Windows PowerShell

```powershell
git clone https://github.com/vvlkcodes/UnPing.git
cd UnPing
flutter pub get
flutter analyze
flutter test
flutter run
```

To build a debug APK:

```powershell
flutter build apk --debug
```

To build the release APK:

```powershell
flutter build apk --release
```

Flutter writes APK output under `build\app\outputs\flutter-apk\`. The exact filename is printed by the build command. To install the generated release APK with ADB, use the path printed by Flutter, for example:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" install -r ".\build\app\outputs\flutter-apk\app-release.apk"
```

The repository also includes [`build_and_install_release.ps1`](build_and_install_release.ps1), which resolves packages, runs tests, builds a release APK and attempts installation on a connected device.

### Release signing

The checked-in APK is intended for direct installation and testing. The Android Gradle configuration falls back to the local debug signing key when no release key is configured. For repeatable updates, create a private upload keystore and configure `android/key.properties` using [`android/key.properties.example`](android/key.properties.example). Never commit the keystore or `android/key.properties`; both are excluded by `.gitignore`. A Play Store release needs a permanent signing setup and the relevant Play Console checks.

## Project map

```text
lib/
  main.dart                         Flutter screens and app UI
  core/notifications/               Notification bridge and classification
  core/ai/                          Super Reply provider services
  widgets/                          Reusable UI components
android/app/src/main/java/com/unping/unping/
  MainActivity.java                 Flutter/Android method channel
  UnpingNotificationListener.java  Android notification listener
  NotificationDatabase.java        Local notification persistence
  ProviderKeyStore.java             Provider-key encryption
test/                               Flutter tests
docs/                               Scope, audit, privacy and reply notes
releases/                           Downloadable Android APK
```

## Development checks

The GitHub Actions workflow runs `flutter pub get`, `flutter analyze`, `flutter test` and a debug APK build on pushes and pull requests to `main` or `master`. Run the same checks locally before submitting changes.

## Known limitations

- Local notification history is not encrypted at the database layer.
- Retention is capped at 250 records; per-app exclusion and configurable retention are not implemented.
- AI requests go directly from the app to the chosen provider. A protected backend is needed before distributing provider credentials as a public multi-user service.
- Redaction cannot guarantee removal of all personal or confidential information.
- Notification capture and battery behavior can vary across Android versions and manufacturers. Verify on the target devices.
- [`docs/PRIVACY_POLICY_TEMPLATE.md`](docs/PRIVACY_POLICY_TEMPLATE.md) is a template and must be completed with the actual developer and data-practice details before public distribution.

## More documentation

- [Direct reply behavior](docs/DIRECT_REPLY_BEHAVIOUR.md)
- [MVP scope](docs/MVP_SCOPE.md)
- [Remaining audit risks](docs/AUDIT_REMAINING_RISKS.md)
- [Privacy policy template](docs/PRIVACY_POLICY_TEMPLATE.md)
- [Change log](CHANGELOG_PHASE_AUDIT.md)

## License

No license file is currently included. Unless a license is added, normal copyright restrictions apply; contact the repository owner before redistributing or modifying this project outside the rights granted by applicable law.
