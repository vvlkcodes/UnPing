package com.unping.unping;

import android.content.ContentValues;
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public class NotificationDatabase extends SQLiteOpenHelper {
    private static final String DATABASE_NAME = "unping_notifications.db";
    private static final int DATABASE_VERSION = 2;
    private static final int MAX_ITEMS = 250;
    private final Context appContext;

    public NotificationDatabase(Context context) {
        super(context.getApplicationContext(), DATABASE_NAME, null, DATABASE_VERSION);
        appContext = context.getApplicationContext();
    }

    @Override
    public void onCreate(SQLiteDatabase db) {
        db.execSQL(
            "CREATE TABLE notifications (" +
            "id INTEGER PRIMARY KEY AUTOINCREMENT," +
            "notification_key TEXT NOT NULL UNIQUE," +
            "package_name TEXT NOT NULL," +
            "app_name TEXT NOT NULL," +
            "title TEXT NOT NULL," +
            "content TEXT NOT NULL," +
            "posted_at INTEGER NOT NULL," +
            "can_reply INTEGER NOT NULL DEFAULT 0" +
            ")"
        );
        db.execSQL("CREATE INDEX idx_notifications_posted_at ON notifications(posted_at DESC)");
    }

    @Override
    public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
        if (oldVersion < 2) {
            db.execSQL(
                "ALTER TABLE notifications ADD COLUMN can_reply INTEGER NOT NULL DEFAULT 0"
            );
        }
    }

    public synchronized void save(
            String key,
            String packageName,
            String appName,
            String title,
            String content,
            long postedAt,
            boolean canReply) {
        if (key == null || key.isEmpty()) {
            key = packageName + ":" + postedAt + ":" + title;
        }

        SQLiteDatabase db = getWritableDatabase();
        ContentValues values = new ContentValues();
        values.put("notification_key", key);
        values.put("package_name", packageName == null ? "" : packageName);
        values.put("app_name", appName == null ? "Unknown app" : appName);
        values.put("title", title == null ? "" : title);
        values.put("content", content == null ? "" : content);
        values.put("posted_at", postedAt);
        values.put("can_reply", canReply ? 1 : 0);

        // The Android notification key identifies the actual notification.
        // Upsert only by that key: distinct messages can legitimately have
        // identical sender, title and body when sent close together.
        db.beginTransaction();
        try {
            db.insertWithOnConflict(
                "notifications", null, values, SQLiteDatabase.CONFLICT_REPLACE
            );
            db.execSQL(
                "DELETE FROM notifications WHERE id NOT IN " +
                "(SELECT id FROM notifications ORDER BY posted_at DESC LIMIT " + MAX_ITEMS + ")"
            );
            db.setTransactionSuccessful();
        } finally {
            db.endTransaction();
        }
    }

    public synchronized List<Map<String, Object>> getAll() {
        List<Map<String, Object>> items = new ArrayList<>();
        SQLiteDatabase db = getReadableDatabase();

        try (Cursor cursor = db.rawQuery(
                "SELECT notification_key, package_name, app_name, title, content, " +
                "posted_at, can_reply FROM notifications ORDER BY posted_at DESC LIMIT " +
                MAX_ITEMS, null)) {
            while (cursor.moveToNext()) {
                String packageName = cursor.getString(1);
                String storedAppName = cursor.getString(2);
                String resolvedAppName = resolveAppName(packageName, storedAppName);
                if (!resolvedAppName.equals(storedAppName)) {
                    ContentValues correction = new ContentValues();
                    correction.put("app_name", resolvedAppName);
                    db.update(
                        "notifications", correction, "notification_key = ?",
                        new String[] { cursor.getString(0) }
                    );
                }
                Map<String, Object> item = new HashMap<>();
                item.put("key", cursor.getString(0));
                item.put("packageName", packageName);
                item.put("appName", resolvedAppName);
                item.put("title", cursor.getString(3));
                item.put("content", cursor.getString(4));
                item.put("postedAt", cursor.getLong(5));
                item.put("canReply", cursor.getInt(6) == 1);
                items.add(item);
            }
        }
        return items;
    }

    private String resolveAppName(String packageName, String storedAppName) {
        if (packageName == null || packageName.isEmpty()) {
            return storedAppName == null || storedAppName.isEmpty() ? "Unknown app" : storedAppName;
        }
        try {
            PackageManager manager = appContext.getPackageManager();
            ApplicationInfo info = manager.getApplicationInfo(packageName, 0);
            CharSequence label = manager.getApplicationLabel(info);
            if (label != null && label.length() > 0) return label.toString();
        } catch (PackageManager.NameNotFoundException ignored) {
            // The source app may have been uninstalled; preserve a useful stored label.
        } catch (RuntimeException ignored) {
            // OEM package managers can reject lookups while the device is booting.
        }
        if (storedAppName == null || storedAppName.isEmpty() || storedAppName.equals(packageName)) {
            return packageName;
        }
        return storedAppName;
    }

    public synchronized void clearAll() {
        getWritableDatabase().delete("notifications", null, null);
    }
}
