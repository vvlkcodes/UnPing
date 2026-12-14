import 'package:flutter/services.dart';

class NotificationItem {
  final String key;
  final String packageName;
  final String appName;
  final String title;
  final String content;
  final int postedAt;
  final bool canReply;

  const NotificationItem({
    required this.key,
    required this.packageName,
    required this.appName,
    required this.title,
    required this.content,
    required this.postedAt,
    required this.canReply,
  });

  factory NotificationItem.fromMap(Map<dynamic, dynamic> map) {
    return NotificationItem(
      key: map['key']?.toString() ?? '',
      packageName: map['packageName']?.toString() ?? '',
      appName: map['appName']?.toString() ?? 'Unknown app',
      title: map['title']?.toString() ?? '',
      content: map['content']?.toString() ?? '',
      postedAt: (map['postedAt'] as num?)?.toInt() ?? 0,
      canReply: map['canReply'] == true || map['canReply'] == 1,
    );
  }

  String get displayTitle => title.trim().isEmpty ? appName : title;
}

class InlineReplyResult {
  final bool submitted;
  final String status;
  final String message;

  const InlineReplyResult({
    required this.submitted,
    required this.status,
    required this.message,
  });

  factory InlineReplyResult.fromMap(Map<dynamic, dynamic> map) {
    return InlineReplyResult(
      submitted: map['submitted'] == true,
      status: map['status']?.toString() ?? 'unknown',
      message: map['message']?.toString() ?? 'Android did not confirm the reply action.',
    );
  }
}

class NotificationBridge {
  static const MethodChannel _methods =
      MethodChannel('com.unping/notifications');
  static const EventChannel _events =
      EventChannel('com.unping/notification_stream');

  static Future<bool> hasAccess() async {
    try {
      return await _methods.invokeMethod<bool>('hasNotificationAccess') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> openAccessSettings() async {
    try {
      await _methods.invokeMethod<void>('openNotificationAccessSettings');
    } on PlatformException {
      // Permission remains unchanged if Android cannot open Settings.
    } on MissingPluginException {
      // Native integration is unavailable in widget tests/non-Android builds.
    }
  }

  static Future<List<NotificationItem>> loadNotifications() async {
    try {
      final result =
          await _methods.invokeMethod<List<dynamic>>('getNotifications');
      return (result ?? const [])
          .whereType<Map>()
          .map(NotificationItem.fromMap)
          .toList();
    } on MissingPluginException {
      return [];
    }
  }

  static Future<void> clearNotifications() async {
    try {
      await _methods.invokeMethod<void>('clearNotifications');
    } on MissingPluginException {
      // Not available in widget tests/non-Android builds.
    }
  }

  static Future<bool> openNotification(String key) async {
    try {
      return await _methods.invokeMethod<bool>(
              'openNotification', {'key': key}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> dismissNotification(String key) async {
    try {
      return await _methods.invokeMethod<bool>(
              'dismissNotification', {'key': key}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> snoozeNotification(
    String key, {
    Duration duration = const Duration(hours: 1),
  }) async {
    try {
      return await _methods.invokeMethod<bool>('snoozeNotification', {
            'key': key,
            'durationMs': duration.inMilliseconds,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> sendInlineReply(String key, String reply) async {
    try {
      return await _methods.invokeMethod<bool>('sendInlineReply', {
            'key': key,
            'reply': reply,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<InlineReplyResult> sendInlineReplyDetailed(
    String key,
    String reply,
  ) async {
    try {
      final result = await _methods.invokeMethod<Map<dynamic, dynamic>>(
        'sendInlineReplyDetailed',
        {'key': key, 'reply': reply},
      );
      if (result == null) {
        return const InlineReplyResult(
          submitted: false,
          status: 'empty_result',
          message: 'Android did not return a reply result.',
        );
      }
      return InlineReplyResult.fromMap(result);
    } on PlatformException {
      return const InlineReplyResult(
        submitted: false,
        status: 'platform_error',
        message: 'Android could not submit the reply.',
      );
    } on MissingPluginException {
      return const InlineReplyResult(
        submitted: false,
        status: 'unsupported_platform',
        message: 'Direct replies are available only on supported Android notifications.',
      );
    }
  }


  static Future<void> saveProviderApiKey(String providerId, String apiKey) async {
    await _methods.invokeMethod<void>('saveProviderApiKey', {'providerId': providerId, 'apiKey': apiKey});
  }

  static Future<String?> getProviderApiKey(String providerId) async {
    return _methods.invokeMethod<String>('getProviderApiKey', {'providerId': providerId});
  }

  static Future<bool> hasProviderApiKey(String providerId) async {
    return await _methods.invokeMethod<bool>('hasProviderApiKey', {'providerId': providerId}) ?? false;
  }

  static Future<void> clearProviderApiKey(String providerId) async {
    await _methods.invokeMethod<void>('clearProviderApiKey', {'providerId': providerId});
  }

  static Future<String> getSelectedReplyProvider() async {
    return await _methods.invokeMethod<String>('getSelectedReplyProvider') ?? 'groq';
  }

  static Future<void> setSelectedReplyProvider(String providerId) async {
    await _methods.invokeMethod<void>('setSelectedReplyProvider', {'providerId': providerId});
  }

  static Future<bool> hasProviderConsent(String providerId) async {
    return await _methods.invokeMethod<bool>('hasProviderConsent', {'providerId': providerId}) ?? false;
  }

  static Future<void> setProviderConsent(String providerId, bool accepted) async {
    await _methods.invokeMethod<void>('setProviderConsent', {'providerId': providerId, 'accepted': accepted});
  }

  static Future<String?> getProviderModel(String providerId) async {
    return _methods.invokeMethod<String>('getProviderModel', {'providerId': providerId});
  }

  static Future<void> setProviderModel(String providerId, String model) async {
    await _methods.invokeMethod<void>('setProviderModel', {'providerId': providerId, 'model': model});
  }

  static Future<String?> getProviderBaseUrl(String providerId) async {
    return _methods.invokeMethod<String>('getProviderBaseUrl', {'providerId': providerId});
  }

  static Future<void> setProviderBaseUrl(String providerId, String url) async {
    await _methods.invokeMethod<void>('setProviderBaseUrl', {'providerId': providerId, 'url': url});
  }

  static Future<void> saveGeminiApiKey(String apiKey) async {
    await _methods.invokeMethod<void>('saveGeminiApiKey', {'apiKey': apiKey});
  }

  static Future<String?> getGeminiApiKey() async {
    return _methods.invokeMethod<String>('getGeminiApiKey');
  }

  static Future<bool> hasGeminiApiKey() async {
    return await _methods.invokeMethod<bool>('hasGeminiApiKey') ?? false;
  }

  static Future<void> clearGeminiApiKey() async {
    await _methods.invokeMethod<void>('clearGeminiApiKey');
  }

  static Future<void> setCloudAiConsent(bool accepted) async {
    await _methods.invokeMethod<void>(
      'setCloudAiConsent',
      {'accepted': accepted},
    );
  }

  static Future<bool> hasCloudAiConsent() async {
    return await _methods.invokeMethod<bool>('hasCloudAiConsent') ?? false;
  }

  static Future<bool> openExternalUrl(String url) async {
    return await _methods.invokeMethod<bool>('openExternalUrl', {'url': url}) ??
        false;
  }

  static Stream<NotificationItem> get notificationStream {
    return _events.receiveBroadcastStream().map((dynamic event) {
      return NotificationItem.fromMap(Map<dynamic, dynamic>.from(event as Map));
    });
  }
}


/// Collapses repeated updates for the same Android notification key only.
/// Two different messages with identical text remain separate inbox items.
List<NotificationItem> deduplicateNotifications(
  Iterable<NotificationItem> source,
) {
  final byKey = <String, NotificationItem>{};
  final keyless = <NotificationItem>[];

  for (final item in source) {
    final key = item.key.trim();
    if (key.isEmpty) {
      keyless.add(item);
      continue;
    }
    final existing = byKey[key];
    if (existing == null || item.postedAt >= existing.postedAt) {
      byKey[key] = item;
    }
  }

  final result = [...byKey.values, ...keyless]
    ..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  return result;
}
