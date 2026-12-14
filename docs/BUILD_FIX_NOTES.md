# Build Fix Notes

This update fixes two concrete issues reported during local setup:

1. Android launch background resources now reference `@color/launch_background`
   rather than placing a raw hexadecimal color in `android:drawable`.
2. The widget test mocks the notification event channel using a `MethodChannel`
   with the same channel name, so the EventChannel listen/cancel handshake can
   be answered by the test messenger without an invalid Dart type assignment.

After replacing the project, run from the folder containing `pubspec.yaml`:

```powershell
flutter clean
flutter pub get
flutter test
flutter analyze
flutter build apk --debug
```

The `flutter analyze` output may still contain informational deprecation/lint notices
from the SDK/package combination. They are distinct from build errors.


## Device-test hardening update

This update is based on the reported Vivo Y73 test results.

- Added Dart-side deduplication for identical notification callbacks received
  within 2.5 seconds, while preserving the newest Android notification key.
- Added the same narrow duplicate-collapse rule to the local SQLite store.
- Added Android package visibility declarations for common notification apps
  and explicit friendly-name fallbacks (WhatsApp, Telegram, Gmail, ChatGPT,
  Google Pay, PhonePe, Paytm, and others).
- Reworked inline reply dispatch to re-fetch the active notification, prefer a
  Reply-labelled action, try alternate free-form RemoteInput actions, and log
  expired PendingIntent failures for diagnosis.
- Added widget tests for duplicate collapse and preservation of later identical
  messages.

Important: Android inline reply is only possible while the source notification
is active and its app exposes a free-form RemoteInput action. Unping cannot
force-reply to notifications whose app does not expose that action or whose
PendingIntent has expired. In those cases, use Open to continue in the source
app. Real WhatsApp reply behavior must still be confirmed on the Vivo device.
