# Audit: remaining risks and decisions

1. **Database encryption:** local SQLite remains unencrypted at the database layer. Choose and validate a maintained SQLCipher-compatible Android/Flutter integration before enabling it; migration and backup behavior need testing.
2. **Capture exclusions and retention:** per-app exclusion UI/storage and user-configurable retention are not implemented. Current retention remains 250 rows.
3. **AI client secrets:** provider keys are encrypted at rest but direct mobile API keys can be extracted from a rooted/compromised device. A protected backend is required for public multi-user distribution.
4. **Streaming:** requests are bounded to 20 seconds with one retry; progressive token streaming is not implemented.
5. **Fallback semantics:** fallback only uses providers with their own saved key and explicit provider consent. Offline suggestions remain available if all cloud providers fail.
6. **Redaction:** email/UPI-like identifiers and common long numeric patterns are masked. Names and physical addresses are not reliably detected; users must not send confidential/banking content.
7. **Android package visibility:** current `<queries>` allowlist remains. Removing it entirely may cause labels to resolve as package IDs. `QUERY_ALL_PACKAGES` is restricted by Google Play and needs policy eligibility/declaration review.
8. **Release signing:** `android/key.properties` and the keystore must be created by the developer. No signing secrets are included in this archive.
9. **Verification:** this environment has no Flutter/Dart SDK installed, so `flutter analyze`, `flutter test`, Android Gradle build and emulator tests could not be executed here. Run the commands in README on the laptop before installing.
10. **Test coverage:** the added unit tests cover privacy helpers and offline fallback only; complete mock-HTTP, widget and Java instrumentation coverage remains outstanding.
