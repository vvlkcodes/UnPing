package com.unping.unping;

import android.app.Notification;
import android.app.PendingIntent;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import android.app.RemoteInput;

import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class UnpingNotificationListener extends NotificationListenerService {
    private static volatile UnpingNotificationListener instance;

    private NotificationDatabase database;
    private volatile boolean connected = false;
    private final ExecutorService databaseExecutor =
        Executors.newSingleThreadExecutor();

    @Override
    public void onCreate() {
        super.onCreate();
        database = new NotificationDatabase(getApplicationContext());
        instance = this;
    }

    @Override
    public void onListenerConnected() {
        super.onListenerConnected();
        connected = true;
        instance = this;
        try {
            StatusBarNotification[] active = getActiveNotifications();
            if (active != null) {
                for (StatusBarNotification item : active) capture(item);
            }
        } catch (RuntimeException error) {
            android.util.Log.w("UnpingListener", "Could not enumerate active notifications on reconnect.");
        }
    }

    @Override
    public void onListenerDisconnected() {
        connected = false;
        super.onListenerDisconnected();
        // Android documents this as the safe point to request a listener rebind.
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                requestRebind(new android.content.ComponentName(
                    this, UnpingNotificationListener.class
                ));
            }
        } catch (RuntimeException error) {
            android.util.Log.w("UnpingListener", "Notification listener rebind request was rejected.");
        }
    }

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        capture(sbn);
    }

    private void capture(StatusBarNotification sbn) {
        if (sbn == null || database == null) return;

        final String packageName = sbn.getPackageName();
        if (packageName == null || packageName.equals(getPackageName())) return;

        Notification notification = sbn.getNotification();
        Bundle extras = notification == null ? null : notification.extras;

        String title = "";
        String content = "";
        if (extras != null) {
            title = asString(extras.getCharSequence(Notification.EXTRA_TITLE));
            content = asString(extras.getCharSequence(Notification.EXTRA_BIG_TEXT));
            if (content.isEmpty()) {
                content = asString(extras.getCharSequence(Notification.EXTRA_TEXT));
            }
            if (content.isEmpty()) {
                CharSequence[] lines =
                    extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES);
                if (lines != null && lines.length > 0) {
                    StringBuilder builder = new StringBuilder();
                    for (CharSequence line : lines) {
                        if (line != null && line.length() > 0) {
                            if (builder.length() > 0) builder.append("\n");
                            builder.append(line);
                        }
                    }
                    content = builder.toString();
                }
            }
        }

        String appName = resolveAppName(packageName);


        final String finalTitle = title;
        final String finalContent = content;
        final String finalAppName = appName;
        final String notificationKey =
            sbn.getKey() == null ? packageName + ":" + sbn.getPostTime() : sbn.getKey();
        final long postedAt = sbn.getPostTime();
        final boolean canReply = hasInlineReplyAction(notification);

        Map<String, Object> payload = new HashMap<>();
        payload.put("key", notificationKey);
        payload.put("packageName", packageName);
        payload.put("appName", finalAppName);
        payload.put("title", finalTitle);
        payload.put("content", finalContent);
        payload.put("postedAt", postedAt);
        payload.put("canReply", canReply);

        try {
            databaseExecutor.execute(() -> {
                try {
                    database.save(notificationKey, packageName, finalAppName,
                        finalTitle, finalContent, postedAt, canReply);
                } catch (RuntimeException error) {
                    android.util.Log.e("UnpingListener",
                        "Could not save a notification locally", error);
                }
                MainActivity.publishCapturedNotification(payload);
            });
        } catch (java.util.concurrent.RejectedExecutionException error) {
            // The listener may be shutting down; a later notification will retry.
        }
    }

    private String resolveAppName(String packageName) {
        // Friendly fallbacks keep the UI readable even if an OEM restricts
        // package metadata visibility or the source app is no longer installed.
        Map<String, String> knownNames = new HashMap<>();
        knownNames.put("com.whatsapp", "WhatsApp");
        knownNames.put("com.whatsapp.w4b", "WhatsApp Business");
        knownNames.put("org.telegram.messenger", "Telegram");
        knownNames.put("com.facebook.orca", "Messenger");
        knownNames.put("com.instagram.android", "Instagram");
        knownNames.put("com.google.android.gm", "Gmail");
        knownNames.put("com.google.android.apps.messaging", "Google Messages");
        knownNames.put("com.google.android.apps.nbu.paisa.user", "Google Pay");
        knownNames.put("com.phonepe.app", "PhonePe");
        knownNames.put("net.one97.paytm", "Paytm");
        knownNames.put("com.openai.chatgpt", "ChatGPT");
        knownNames.put("com.google.android.googlequicksearchbox", "Google");
        knownNames.put("com.android.systemui", "Android System");

        try {
            CharSequence label = getPackageManager().getApplicationLabel(
                getPackageManager().getApplicationInfo(packageName, 0)
            );
            if (label != null && label.length() > 0) return label.toString();
        } catch (Exception error) {
            android.util.Log.d("UnpingListener", "Package label lookup unavailable; using fallback label.");
        }
        String known = knownNames.get(packageName);
        return known == null ? packageName : known;
    }

    private boolean hasInlineReplyAction(Notification notification) {
        if (notification == null || notification.actions == null) return false;
        for (Notification.Action action : notification.actions) {
            if (action == null || action.actionIntent == null) continue;
            RemoteInput[] inputs = action.getRemoteInputs();
            if (inputs == null) continue;
            for (RemoteInput input : inputs) {
                if (input.getAllowFreeFormInput()) return true;
            }
        }
        return false;
    }

    public static boolean sendInlineReply(String key, String reply) {
        Map<String, Object> result = sendInlineReplyDetailed(key, reply);
        return Boolean.TRUE.equals(result.get("submitted"));
    }

    /**
     * Submits a reply through the source app's own notification RemoteInput action.
     * This cannot work when the source app does not expose an active free-form
     * reply action in its notification.
     */
    public static Map<String, Object> sendInlineReplyDetailed(String key, String reply) {
        Map<String, Object> outcome = new HashMap<>();
        outcome.put("submitted", false);
        UnpingNotificationListener service = instance;
        if (service == null || !service.connected) {
            outcome.put("status", "listener_unavailable");
            outcome.put("message", "Notification access is not currently connected.");
            return outcome;
        }
        if (key == null || reply == null || reply.trim().isEmpty()) {
            outcome.put("status", "invalid_request");
            outcome.put("message", "The reply or notification reference is missing.");
            return outcome;
        }

        try {
            // Always fetch the current notification; an older PendingIntent may
            // have been cancelled when the source app updated its notification.
            StatusBarNotification sbn = service.findActiveNotification(key);
            if (sbn == null) {
                outcome.put("status", "notification_expired");
                outcome.put("message", "The original notification is no longer active.");
                return outcome;
            }
            Notification notification = sbn.getNotification();
            if (notification == null || notification.actions == null ||
                    notification.actions.length == 0) {
                outcome.put("status", "no_reply_action");
                outcome.put("message", "The source app did not expose a reply action.");
                return outcome;
            }

            Notification.Action[] actions = notification.actions;
            // Prefer an action labelled Reply, then try other free-form actions.
            for (int pass = 0; pass < 2; pass++) {
                for (Notification.Action action : actions) {
                    if (action == null || action.actionIntent == null) continue;
                    CharSequence title = action.title;
                    boolean labelledReply = title != null &&
                        title.toString().toLowerCase(java.util.Locale.ROOT).contains("reply");
                    if ((pass == 0 && !labelledReply) || (pass == 1 && labelledReply)) continue;

                    RemoteInput[] inputs = action.getRemoteInputs();
                    if (inputs == null || inputs.length == 0) continue;
                    Bundle results = new Bundle();
                    boolean hasFreeFormInput = false;
                    for (RemoteInput input : inputs) {
                        if (input != null && input.getAllowFreeFormInput()) {
                            results.putCharSequence(input.getResultKey(), reply);
                            hasFreeFormInput = true;
                        }
                    }
                    if (!hasFreeFormInput) continue;

                    Intent fillInIntent = new Intent();
                    RemoteInput.addResultsToIntent(inputs, fillInIntent, results);
                    try {
                        action.actionIntent.send(service, 0, fillInIntent);
                        outcome.put("submitted", true);
                        outcome.put("status", "submitted");
                        outcome.put("message", "Reply submitted through the app's notification action.");
                        return outcome;
                    } catch (PendingIntent.CanceledException canceled) {
                        // Try another exposed action if available.
                    }
                }
            }
            outcome.put("status", "no_usable_reply_action");
            outcome.put("message", "No active free-form reply action is available.");
            return outcome;
        } catch (RuntimeException error) {
            outcome.put("status", "reply_failed");
            outcome.put("message", "Android could not submit this reply.");
            return outcome;
        }
    }

    public static boolean openOriginalNotification(String key) {
        UnpingNotificationListener service = instance;
        if (service == null || !service.connected || key == null) return false;
        try {
            StatusBarNotification sbn = service.findActiveNotification(key);
            if (sbn == null) return false;
            PendingIntent intent = sbn.getNotification().contentIntent;
            if (intent == null) return false;
            intent.send();
            return true;
        } catch (PendingIntent.CanceledException | RuntimeException error) {
            android.util.Log.w("UnpingListener", "Original notification action is no longer available.");
            return false;
        }
    }

    public static boolean dismiss(String key) {
        UnpingNotificationListener service = instance;
        if (service == null || !service.connected || key == null) return false;
        try {
            service.cancelNotification(key);
            return true;
        } catch (RuntimeException error) {
            android.util.Log.w("UnpingListener", "Notification action failed.");
            return false;
        }
    }

    public static boolean snooze(String key, long durationMs) {
        UnpingNotificationListener service = instance;
        if (service == null || !service.connected || key == null ||
                Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false;
        try {
            service.snoozeNotification(key, Math.max(60_000L, durationMs));
            return true;
        } catch (RuntimeException error) {
            android.util.Log.w("UnpingListener", "Notification action failed.");
            return false;
        }
    }

    private StatusBarNotification findActiveNotification(String key) {
        try {
            StatusBarNotification[] active = getActiveNotifications();
            if (active == null) return null;
            for (StatusBarNotification item : active) {
                if (key.equals(item.getKey())) return item;
            }
        } catch (RuntimeException error) {
            android.util.Log.w("UnpingListener", "Active notification lookup failed.");
        }
        return null;
    }

    private String asString(CharSequence value) {
        return value == null ? "" : value.toString();
    }

    @Override
    public void onDestroy() {
        connected = false;
        if (instance == this) instance = null;
        databaseExecutor.shutdown();
        if (database != null) database.close();
        super.onDestroy();
    }
}
