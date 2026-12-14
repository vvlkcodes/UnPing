# Direct reply behaviour

Unping does not send messages by automating another app's user interface.

## One-tap direct reply

When an active Android notification contains a free-form `RemoteInput` action,
Unping can submit the selected suggestion through that notification action.
The user taps a suggestion in Super Reply; Unping fetches the current active
notification and invokes the source app's own `PendingIntent`. This is the
supported native path used by messaging apps that expose inline reply actions.

A successful `PendingIntent.send()` means Android accepted the action for
delivery. It does not prove that the remote recipient received or read the
message, so the UI says "submitted" and asks the user to verify delivery.

## Fallback

If the source app does not expose a free-form reply action, the notification is
no longer active, or its `PendingIntent` has expired, Unping copies the chosen
text and opens the original notification when its content intent is still
available. The user must paste and send manually.

This limitation is imposed by the source app's notification contract and
Android's notification APIs. Unping cannot manufacture a `RemoteInput` action
for another app. Accessibility-based UI automation is intentionally not used:
it would require powerful user-granted access, be fragile across app versions,
and create additional privacy and Play policy risks.

## Compatibility

Availability varies by app, notification type, Android version, app settings,
and whether the notification is still active. A normal message notification
may expose inline reply while a grouped, silent, promotional, or news
notification from the same app may not.
