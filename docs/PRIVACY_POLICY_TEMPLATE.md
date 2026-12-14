# Unping Privacy Policy (Template)

_Last updated: [DATE]_

This template must be completed and reviewed by the app publisher before distribution. Replace every bracketed placeholder.

## Publisher
[DEVELOPER / COMPANY NAME] ("we") publishes Unping. Contact: [PRIVACY CONTACT EMAIL].

## Notification access
If you enable Android notification access, Unping can read notification information Android exposes, which may include app name, sender, title, message preview and timestamp. This information is used to organize notifications and show local insights. Notification history is stored in the app's private local database on your device.

## Optional cloud reply generation
Cloud AI is disabled until you enable it and accept the in-app notice. When you request Super Reply for an individual notification, Unping sends the selected notification's title and text (after best-effort redaction) to the provider you selected (Groq, Google Gemini or OpenRouter). The provider processes the request under its own terms and privacy policy. We do not send the entire inbox or run cloud generation in the background. Do not submit banking alerts, passwords, OTPs or confidential conversations.

## API keys
Provider API keys are stored encrypted using Android Keystore-backed encryption on the device. Direct client-side storage cannot guarantee protection against a sufficiently capable device attacker. Keys are not sent to Unping-operated servers in this version.

## Retention and deletion
Notification history is currently retained locally up to a fixed maximum of 250 records. You can clear history from Settings. Uninstalling the app removes its private app data, subject to Android backup/device behavior.

## Sharing
Unping has no Unping-operated account or sync backend in this version. If you use cloud AI, selected text is shared with the provider you configure as described above.

## Children's privacy
[DESCRIBE WHETHER THE APP IS DIRECTED TO CHILDREN AND THE APPLICABLE POLICY.]

## Security and changes
[DESCRIBE YOUR SECURITY CONTACT AND INCIDENT PROCESS.] We may update this policy; the latest version will be published at [PUBLIC POLICY URL].

## Provider policies
- Groq: https://groq.com/privacy-policy/
- Google: https://policies.google.com/privacy
- OpenRouter: https://openrouter.ai/privacy
