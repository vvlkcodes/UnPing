import 'notification_bridge.dart';

enum NotificationPriority { high, medium, low }

class NotificationClassification {
  final String category;
  final NotificationPriority priority;
  final String reason;

  const NotificationClassification({
    required this.category,
    required this.priority,
    required this.reason,
  });

  String get priorityLabel => switch (priority) {
        NotificationPriority.high => 'High',
        NotificationPriority.medium => 'Medium',
        NotificationPriority.low => 'Low',
      };
}

/// Offline, deterministic baseline classification.
/// This does not use an LLM; it provides a predictable foundation for later
/// personalization and on-device language-model integration.
class NotificationClassifier {
  static NotificationClassification classify(NotificationItem item) {
    final app = '${item.appName} ${item.packageName}'.toLowerCase();
    final text = '${item.title} ${item.content}'.toLowerCase();

    final category = _category(app, text);
    final priority = _priority(text, category);

    final reason = switch (priority) {
      NotificationPriority.high => 'Contains a potentially time-sensitive or security-related signal',
      NotificationPriority.low => 'Looks promotional, repetitive, or informational',
      NotificationPriority.medium => 'Relevant update; review when convenient',
    };

    return NotificationClassification(
      category: category,
      priority: priority,
      reason: reason,
    );
  }

  static String _category(String app, String text) {
    if (_containsAny(app, [
      'whatsapp', 'telegram', 'signal', 'messenger', 'messages',
      'com.google.android.apps.messaging', 'com.android.mms'
    ])) {
      return 'Personal';
    }
    if (_containsAny(app, [
      'gmail', 'outlook', 'mail', 'protonmail', 'thunderbird'
    ])) {
      return 'Email';
    }
    if (_containsAny(app, [
      'news', 'inshorts', 'reuters', 'bbc', 'cnn', 'ndtv', 'times of india',
      'toi', 'google news', 'magazines', 'feedly', 'the hindu', 'economic times'
    ])) {
      return 'News';
    }
    if (_containsAny(app, [
      'phonepe', 'paytm', 'gpay', 'google pay', 'bank', 'banking', 'cred',
      'bhim', 'upi', 'finance'
    ]) || _containsAny(text, [
      'credited to your account', 'debited from your account',
      'bank transaction', 'upi transaction'
    ])) {
      return 'Finance';
    }
    if (_containsAny(app, [
      'amazon', 'flipkart', 'myntra', 'meesho', 'shopping', 'ajio'
    ])) {
      return 'Shopping';
    }
    if (_containsAny(app, [
      'swiggy', 'zomato', 'blinkit', 'zepto', 'dunzo', 'delivery',
      'delhivery', 'ecom'
    ])) {
      return 'Delivery';
    }
    if (_containsAny(app, [
      'instagram', 'facebook', 'threads', 'twitter', 'x.com', 'snapchat',
      'reddit', 'pinterest', 'linkedin', 'tiktok'
    ])) {
      return 'Social';
    }
    if (_containsAny(app, [
      'classroom', 'canvas', 'moodle', 'blackboard', 'school', 'college',
      'education', 'coursera', 'udemy'
    ]) || _containsAny(text, [
      'assignment due', 'class starts', 'exam timetable', 'exam result'
    ])) {
      return 'Education';
    }
    if (_containsAny(text, [
      'meeting', 'calendar invite', 'appointment', 'scheduled at',
      'reminder:'
    ])) {
      return 'Reminder';
    }
    if (_containsAny(text, [
      'order placed', 'order confirmed', 'out for delivery',
      'delivery attempted', 'package has shipped'
    ])) {
      return 'Delivery';
    }
    if (_containsAny(text, [
      'sale ends', 'limited time offer', 'coupon code', 'discount',
      'special offer', 'buy now'
    ])) {
      return 'Promotions';
    }
    return 'Other';
  }

  static NotificationPriority _priority(String text, String category) {
    const highSignals = [
      'emergency', 'urgent', 'fraud', 'suspicious activity', 'security alert',
      'account blocked', 'account suspended', 'payment failed',
      'transaction failed', 'unauthorized', 'deadline today', 'due today',
      'expires today', 'final reminder', 'action required immediately',
      'meeting starts now', 'critical alert', 'fire alert', 'earthquake',
      'severe weather', 'breaking news'
    ];
    const lowSignals = [
      'sale', 'discount', 'coupon', 'promo', 'promotional', 'special offer',
      'limited time offer', 'recommended for you', 'new post', 'liked your',
      'started following', 'people you may know', 'trending now',
      'sponsored'
    ];
    const mediumSignals = [
      'reminder', 'appointment', 'meeting', 'assignment', 'class',
      'order confirmed', 'out for delivery', 'payment received',
      'transaction successful', 'new message', 'replied to', 'mentioned you',
      'commented on', 'has shared', 'calendar'
    ];

    if (_containsAny(text, highSignals)) return NotificationPriority.high;
    if (_containsAny(text, lowSignals)) return NotificationPriority.low;
    if (category == 'News') return NotificationPriority.medium;
    if (_containsAny(text, mediumSignals)) return NotificationPriority.medium;

    // Unknown content remains visible as Medium rather than silently treated
    // as unimportant.
    return NotificationPriority.medium;
  }

  static bool _containsAny(String source, List<String> terms) =>
      terms.any(source.contains);
}

/// Conservative local policy for showing reply controls. It deliberately
/// avoids offering a reply action for transactional, promotional, news, and
/// system notifications even when their source exposes unrelated actions.
class SmartReplyAvailabilityPolicy {
  static bool isEligible(NotificationItem item) {
    final app = '${item.appName} ${item.packageName}'.toLowerCase();
    final classification = NotificationClassifier.classify(item);
    if (const ['News', 'Finance', 'Shopping', 'Delivery', 'Promotions']
        .contains(classification.category)) {
      return false;
    }
    if (_containsAny(app, [
      'android system', 'com.android.systemui', 'system ui', 'weather',
      'news', 'swiggy', 'zomato', 'zepto', 'blinkit', 'amazon', 'flipkart',
      'bank', 'phonepe', 'paytm', 'google pay', 'gpay', 'shopping'
    ])) {
      return false;
    }
    final communicationApp = _containsAny(app, [
      'whatsapp', 'messenger', 'facebook', 'instagram', 'telegram', 'signal',
      'snapchat', 'twitter', 'x.com', 'linkedin', 'gmail', 'outlook', 'mail',
      'messages', 'sms', 'mms', 'com.google.android.apps.messaging',
      'com.android.mms'
    ]);
    final text = '${item.title} ${item.content}'.trim();
    // Unknown apps remain eligible only when their notification looks like a
    // conversational message; this keeps the registry extensible without
    // exposing reply UI for ordinary alerts.
    final conversational = text.isNotEmpty &&
        (text.contains('?') ||
            RegExp(r'\b(hi|hello|hey|can you|could you|are you|thanks|thank you|meeting|reply)\b', caseSensitive: false).hasMatch(text));
    return communicationApp || conversational;
  }

  static bool _containsAny(String source, List<String> terms) =>
      terms.any(source.contains);
}
