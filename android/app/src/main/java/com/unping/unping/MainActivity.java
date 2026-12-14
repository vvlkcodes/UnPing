package com.unping.unping;

import android.content.ComponentName;
import android.content.Intent;
import android.provider.Settings;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;

import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    private static final String METHOD_CHANNEL = "com.unping/notifications";
    private static final String EVENT_CHANNEL = "com.unping/notification_stream";

    private static volatile EventChannel.EventSink eventSink;
    private static Handler mainHandler;
    private final ExecutorService databaseExecutor = Executors.newSingleThreadExecutor();

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        mainHandler = new Handler(Looper.getMainLooper());

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), METHOD_CHANNEL)
            .setMethodCallHandler((call, result) -> {
                switch (call.method) {
                    case "hasNotificationAccess":
                        result.success(hasNotificationAccess());
                        break;
                    case "openNotificationAccessSettings":
                        try {
                            Intent intent = new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS);
                            startActivity(intent);
                            result.success(true);
                        } catch (Exception exception) {
                            result.error("SETTINGS_ERROR", exception.getMessage(), null);
                        }
                        break;
                    case "getNotifications":
                        // SQLite reads can block on slow storage; keep them off
                        // the Flutter UI thread so launch remains responsive.
                        try {
                            databaseExecutor.execute(() -> {
                                NotificationDatabase database = null;
                                try {
                                    database = new NotificationDatabase(getApplicationContext());
                                    List<Map<String, Object>> items = database.getAll();
                                    mainHandler.post(() -> result.success(items));
                                } catch (RuntimeException error) {
                                    mainHandler.post(() -> result.error(
                                        "DATABASE_READ_ERROR",
                                        "Could not load notification history.",
                                        null
                                    ));
                                } finally {
                                    if (database != null) database.close();
                                }
                            });
                        } catch (java.util.concurrent.RejectedExecutionException error) {
                            result.error(
                                "DATABASE_READ_ERROR",
                                "Notification storage is unavailable.",
                                null
                            );
                        }
                        break;
                    case "clearNotifications":
                        try {
                            databaseExecutor.execute(() -> {
                                NotificationDatabase database = null;
                                try {
                                    database = new NotificationDatabase(getApplicationContext());
                                    database.clearAll();
                                    mainHandler.post(() -> result.success(null));
                                } catch (RuntimeException error) {
                                    mainHandler.post(() -> result.error(
                                        "DATABASE_CLEAR_ERROR",
                                        "Could not clear notification history.",
                                        null
                                    ));
                                } finally {
                                    if (database != null) database.close();
                                }
                            });
                        } catch (java.util.concurrent.RejectedExecutionException error) {
                            result.error(
                                "DATABASE_CLEAR_ERROR",
                                "Notification storage is unavailable.",
                                null
                            );
                        }
                        break;
                    case "saveProviderApiKey": {
                        String providerId = call.argument("providerId");
                        String apiKey = call.argument("apiKey");
                        try {
                            ProviderKeyStore.save(getApplicationContext(), providerId, apiKey);
                            result.success(null);
                        } catch (Exception error) {
                            result.error("KEY_SAVE_ERROR", "Could not securely save the provider API key.", null);
                        }
                        break;
                    }
                    case "getProviderApiKey": {
                        String providerId = call.argument("providerId");
                        try {
                            result.success(ProviderKeyStore.read(getApplicationContext(), providerId));
                        } catch (Exception error) {
                            result.error("KEY_READ_ERROR", "Could not read the saved provider API key. Re-enter it in Settings.", null);
                        }
                        break;
                    }
                    case "hasProviderApiKey": {
                        String providerId = call.argument("providerId");
                        try {
                            result.success(ProviderKeyStore.hasKey(getApplicationContext(), providerId));
                        } catch (Exception error) {
                            result.success(false);
                        }
                        break;
                    }
                    case "clearProviderApiKey": {
                        String providerId = call.argument("providerId");
                        try {
                            ProviderKeyStore.clear(getApplicationContext(), providerId);
                            result.success(null);
                        } catch (Exception error) {
                            result.error("KEY_CLEAR_ERROR", "Could not remove the provider API key.", null);
                        }
                        break;
                    }
                    case "getSelectedReplyProvider": {
                        result.success(getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).getString("provider", "groq"));
                        break;
                    }
                    case "setSelectedReplyProvider": {
                        String providerId = call.argument("providerId");
                        if (providerId == null || !providerId.matches("[a-z0-9_-]{1,32}")) {
                            result.error("INVALID_PROVIDER", "Invalid provider selection.", null);
                        } else if (getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).edit().putString("provider", providerId).commit()) {
                            result.success(null);
                        } else {
                            result.error("SETTINGS_SAVE_ERROR", "Could not save provider selection.", null);
                        }
                        break;
                    }
                    case "hasProviderConsent": {
                        String providerId = call.argument("providerId");
                        if (providerId == null || !providerId.matches("[a-z0-9_-]{1,32}")) {
                            result.success(false);
                        } else {
                            result.success(getSharedPreferences("unping_cloud_ai", MODE_PRIVATE)
                                .getBoolean("consent_" + providerId, false));
                        }
                        break;
                    }
                    case "setProviderConsent": {
                        String providerId = call.argument("providerId");
                        Boolean accepted = call.argument("accepted");
                        if (providerId == null || !providerId.matches("[a-z0-9_-]{1,32}")) {
                            result.error("INVALID_PROVIDER", "Invalid provider selection.", null);
                        } else if (getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).edit()
                                .putBoolean("consent_" + providerId, Boolean.TRUE.equals(accepted)).commit()) {
                            result.success(null);
                        } else {
                            result.error("CONSENT_SAVE_ERROR", "Could not save provider consent.", null);
                        }
                        break;
                    }
                    case "getProviderModel": {
                        String providerId = call.argument("providerId");
                        result.success(getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).getString("model_" + providerId, null));
                        break;
                    }
                    case "setProviderModel": {
                        String providerId = call.argument("providerId");
                        String modelId = call.argument("model");
                        if (providerId == null || !providerId.matches("[a-z0-9_-]{1,32}") || modelId == null || modelId.length() > 128) {
                            result.error("INVALID_MODEL", "Invalid model setting.", null);
                        } else {
                            getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).edit().putString("model_" + providerId, modelId).apply();
                            result.success(null);
                        }
                        break;
                    }
                    case "getProviderBaseUrl": {
                        String providerId = call.argument("providerId");
                        result.success(getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).getString("base_url_" + providerId, null));
                        break;
                    }
                    case "setProviderBaseUrl": {
                        String providerId = call.argument("providerId");
                        String url = call.argument("url");
                        if (providerId == null || !providerId.matches("[a-z0-9_-]{1,32}") || url == null || !url.startsWith("https://") || url.length() > 256) {
                            result.error("INVALID_BASE_URL", "Only a valid HTTPS provider URL is allowed.", null);
                        } else {
                            getSharedPreferences("unping_cloud_ai", MODE_PRIVATE).edit().putString("base_url_" + providerId, url).apply();
                            result.success(null);
                        }
                        break;
                    }
                    case "saveGeminiApiKey": {
                        String apiKey = call.argument("apiKey");
                        try {
                            GeminiKeyStore.save(getApplicationContext(), apiKey);
                            result.success(null);
                        } catch (Exception error) {
                            result.error("KEY_SAVE_ERROR", "Could not securely save the Gemini API key.", null);
                        }
                        break;
                    }
                    case "getGeminiApiKey": {
                        try {
                            result.success(GeminiKeyStore.read(getApplicationContext()));
                        } catch (Exception error) {
                            result.error("KEY_READ_ERROR", "Could not read the saved Gemini API key.", null);
                        }
                        break;
                    }
                    case "hasGeminiApiKey":
                        result.success(GeminiKeyStore.hasKey(getApplicationContext()));
                        break;
                    case "clearGeminiApiKey": {
                        try {
                            GeminiKeyStore.clear(getApplicationContext());
                            result.success(null);
                        } catch (Exception error) {
                            result.error("KEY_CLEAR_ERROR", "Could not remove the saved Gemini API key.", null);
                        }
                        break;
                    }
                    case "setCloudAiConsent": {
                        Boolean accepted = call.argument("accepted");
                        boolean saved = getSharedPreferences("unping_cloud_ai", MODE_PRIVATE)
                            .edit()
                            .putBoolean("consent", Boolean.TRUE.equals(accepted))
                            .commit();
                        if (saved) {
                            result.success(null);
                        } else {
                            result.error(
                                "CONSENT_SAVE_ERROR",
                                "Could not save the cloud-AI privacy setting.",
                                null
                            );
                        }
                        break;
                    }
                    case "hasCloudAiConsent":
                        result.success(
                            getSharedPreferences("unping_cloud_ai", MODE_PRIVATE)
                                .getBoolean("consent", false)
                        );
                        break;
                    case "openExternalUrl": {
                        String url = call.argument("url");
                        try {
                            if (url == null || !url.startsWith("https://")) {
                                result.error("INVALID_URL", "Only secure HTTPS links are allowed.", null);
                                break;
                            }
                            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
                            result.success(true);
                        } catch (Exception error) {
                            result.success(false);
                        }
                        break;
                    }
                    case "sendInlineReply": {
                        String key = call.argument("key");
                        String reply = call.argument("reply");
                        result.success(
                            UnpingNotificationListener.sendInlineReply(key, reply)
                        );
                        break;
                    }
                    case "sendInlineReplyDetailed": {
                        String key = call.argument("key");
                        String reply = call.argument("reply");
                        result.success(
                            UnpingNotificationListener.sendInlineReplyDetailed(key, reply)
                        );
                        break;
                    }
                    case "openNotification": {
                        String key = call.argument("key");
                        result.success(
                            UnpingNotificationListener.openOriginalNotification(key)
                        );
                        break;
                    }
                    case "dismissNotification": {
                        String key = call.argument("key");
                        result.success(UnpingNotificationListener.dismiss(key));
                        break;
                    }
                    case "snoozeNotification": {
                        String key = call.argument("key");
                        Number duration = call.argument("durationMs");
                        result.success(UnpingNotificationListener.snooze(
                            key, duration == null ? 3_600_000L : duration.longValue()
                        ));
                        break;
                    }
                    default:
                        result.notImplemented();
                }
            });

        new EventChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), EVENT_CHANNEL)
            .setStreamHandler(new EventChannel.StreamHandler() {
                @Override
                public void onListen(Object arguments, EventChannel.EventSink events) {
                    eventSink = events;
                }

                @Override
                public void onCancel(Object arguments) {
                    eventSink = null;
                }
            });
    }

    @Override
    protected void onDestroy() {
        // Stop publishing to a detached Flutter engine. The notification
        // listener can outlive this Activity while Android keeps the service
        // process alive in the background.
        eventSink = null;
        mainHandler = null;
        databaseExecutor.shutdown();
        super.onDestroy();
    }

    private boolean hasNotificationAccess() {
        String enabledListeners = Settings.Secure.getString(
            getContentResolver(), "enabled_notification_listeners"
        );
        if (enabledListeners == null) return false;

        String expected = new ComponentName(
            this, UnpingNotificationListener.class
        ).flattenToString();

        for (String component : enabledListeners.split(":")) {
            if (expected.equalsIgnoreCase(component)) return true;
        }
        return false;
    }

    public static void publishCapturedNotification(Map<String, Object> notification) {
        Handler handler = mainHandler;
        if (handler == null) return;

        handler.post(() -> {
            EventChannel.EventSink sink = eventSink;
            if (sink != null) sink.success(notification);
        });
    }
}
