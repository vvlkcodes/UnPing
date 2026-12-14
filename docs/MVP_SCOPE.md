# Unping MVP scope

## Implemented in this bundle

- Android `NotificationListenerService` with explicit user-granted access.
- Captures title, available text, source package/app label and timestamp.
- App-private SQLite notification history with a fixed 250-row cap.
- Flutter event stream, local categorization and priority heuristics.
- Searchable inbox, dashboard, insights and history clearing.
- Open, dismiss and snooze for still-active notifications.
- Super Reply cloud providers: Groq, Gemini and OpenRouter.
- OpenAI-compatible API client with configurable model/base URL.
- Per-provider Android Keystore-backed API-key encryption.
- Selected-provider-first fallback through other configured providers; offline templates remain the final fallback.
- OTP/code/passcode request filters and best-effort identifier redaction.
- User-initiated generation and user-controlled copy/inline reply.

## Known limitations / not implemented

- SQLite database contents are not encrypted at rest. SQLCipher/equivalent requires a separate library and migration decision.
- Per-app notification exclusions and configurable retention are not yet implemented.
- Names, physical addresses and all sensitive identifiers are not comprehensively redacted.
- No protected backend; client-held provider keys are extractable by a sufficiently capable attacker.
- No scheduled digest, cloud sync, account system or user-defined classification rules.
- Package visibility uses a limited `<queries>` list and friendly-name fallbacks; no broad `QUERY_ALL_PACKAGES` permission.
- Release signing requires the developer to create and supply a private keystore and `android/key.properties`.
- Java instrumentation tests for Keystore/database/listener behavior and full provider mock-HTTP tests remain to be added.
- Final accessibility, localization and multi-device physical testing are still required.

## Device acceptance checklist

1. Grant notification access and verify the in-app disclosure is understandable.
2. Capture notifications from messaging, mail, news, finance and shopping apps.
3. Verify same-key updates replace the same row while distinct messages remain distinct.
4. Test Groq generation and inspect the reply before use.
5. Test provider failure and confirm the UI retains offline suggestions with a clear error.
6. Verify API keys are not printed to logs.
7. Test copy/open-app fallback and valid Android `RemoteInput` replies.
8. Test on emulator and a physical Vivo device.
