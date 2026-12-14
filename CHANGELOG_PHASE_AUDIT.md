# Unping engineering patch — changelog

## Phase 1 — AI reply reliability (implemented in this patch)
- Added `ReplyProvider`, `GeminiProvider`, `OpenAICompatibleProvider` and `OfflineTemplateProvider`.
- Groq is the default provider; OpenRouter and Gemini remain selectable.
- Added configurable model and OpenAI-compatible HTTPS base URL.
- Added provider-specific Android Keystore AES-GCM key storage and provider-specific consent.
- Added selected-provider-first fallback across providers the user has separately consented to, then offline suggestions.
- Added a single 20-second request deadline, one retry for 429/500/503/504, cancellation token support and injectable `HttpClient` factory.
- Gemini 3.x request now uses `thinkingConfig.thinkingLevel=MINIMAL`, omits explicit temperature, allows 1024 output tokens and distinguishes blocked, empty and MAX_TOKENS responses.
- Files: `lib/core/ai/gemini_reply_service.dart`, `lib/core/notifications/notification_bridge.dart`, `lib/main.dart`, `android/app/src/main/java/com/unping/unping/MainActivity.java`, `android/app/src/main/java/com/unping/unping/ProviderKeyStore.java`.

## Phase 2 — Privacy and safety (partial)
- Improved context-aware secret filtering so ordinary wording such as “pin the message” is not blocked, while requests to share OTP/PIN/password values are blocked.
- Improved best-effort redaction for emails, UPI-like IDs, phone/card-like long digit sequences; short years, times and amounts are preserved.
- Added per-provider consent so fallback does not send a notification to a provider without its own opt-in.
- Added explicit in-app and documentation disclosure that the SQLite database is not encrypted.
- Remaining: SQLCipher migration, app exclusion list, configurable retention, robust name/address detection and automated Keystore invalidation recovery.

## Phase 3 — Architecture and code quality (partial)
- Added a dedicated AI provider service module and removed the direct `material_ui` dependency in favor of Flutter Material.
- Replaced empty Dart catch handlers with user-facing status/fallback messages.
- Removed committed generated `GeneratedPluginRegistrant.java` and stale Gemini/compile fix notes.
- Remaining: split the 2,300-line `main.dart` into feature folders, adopt one state-management framework, and complete catch/log review across all Android code.

## Phase 4 — Android/release readiness (partial)
- Added release signing configuration sourced from untracked `android/key.properties`, R8/minification, resource shrinking and ProGuard keep rules.
- Corrected notification listener `exported=true` while retaining the system-only `BIND_NOTIFICATION_LISTENER_SERVICE` permission.
- Retained listener `requestRebind` handling and added content-free diagnostic logging.
- Added privacy policy template and documented Android package-visibility/Play policy trade-offs.
- Remaining: final Play Console declaration review, generic app-label access strategy, full accessibility validation, battery-optimization UX and physical-device verification.

## Phase 5 — Tests and CI (partial)
- Added unit tests for secret filtering, redaction, harmless PIN wording and offline fallback.
- Added GitHub Actions workflow for `flutter analyze`, `flutter test` and debug APK build.
- Remaining: mock-HTTP tests for every provider/error/retry branch, provider/settings widget tests, Java instrumentation tests and CI execution.

## Phase 6 — Performance (partial)
- Preserved existing off-UI-thread SQLite read/write executor and indexed posted-at ordering.
- Existing UI list virtualization remains in place where implemented.
- Remaining: debounced search review, database indexing for every active query, batched capture and streaming AI output.


## Direct reply improvement (follow-up patch)
- Added a structured native reply result (`submitted`, `status`, `message`) so Flutter can distinguish an unavailable/expired action from a submitted reply.
- Native code fetches the currently active notification at send time, prefers an action labelled Reply, then tries other free-form `RemoteInput` actions.
- A selected suggestion is submitted directly through the source app's `PendingIntent` when supported. If unsupported or expired, Unping copies the suggestion and opens the original notification when possible.
- UI wording now says "submitted" rather than claiming delivery; a successful PendingIntent submission cannot confirm remote delivery.
- Added direct-reply behaviour documentation and unit tests for result mapping.
- Files: `android/app/src/main/java/com/unping/unping/UnpingNotificationListener.java`, `android/app/src/main/java/com/unping/unping/MainActivity.java`, `lib/core/notifications/notification_bridge.dart`, `lib/main.dart`, `test/reply_provider_test.dart`, `docs/DIRECT_REPLY_BEHAVIOUR.md`, `README.md`.

- Follow-up safety fix: every cloud provider now checks both global cloud-AI consent and provider-specific consent before a request; revoking global consent forces offline-only replies.


## Build-error follow-up
- Replaced the complete `lib/main.dart` with the corrected source supplied in the conversation.
- Removed the unnecessary `GlobalMaterialLocalizations` delegate override and corrected the malformed provider-consent statement.
- Added `docs/BUILD_VERIFICATION_STATUS.md` to distinguish completed static checks from Flutter/Gradle checks that still require the local SDK.
