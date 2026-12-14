import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unping/core/notifications/notification_bridge.dart';
import 'package:unping/core/notifications/notification_classifier.dart';
import 'package:unping/core/ai/gemini_reply_service.dart';
import 'package:unping/main.dart';
import 'package:unping/widgets/smart_reply_info_card.dart';

const MethodChannel _notificationMethods =
    MethodChannel('com.unping/notifications');
// EventChannel uses a method-channel listen/cancel handshake under the hood.
// Mock the same channel name with MethodChannel for widget tests.
const MethodChannel _notificationEvents =
    MethodChannel('com.unping/notification_stream');

void configureViewport(
  WidgetTester tester, {
  required double width,
  required double height,
}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void installNativeChannelMocks() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  messenger.setMockMethodCallHandler(_notificationMethods, (call) async {
    switch (call.method) {
      case 'hasNotificationAccess':
        return false;
      case 'getNotifications':
        return <Map<String, Object?>>[];
      case 'openNotificationAccessSettings':
        return true;
      case 'clearNotifications':
      case 'openNotification':
      case 'dismissNotification':
      case 'snoozeNotification':
      case 'sendInlineReply':
        return true;
      case 'hasGeminiApiKey':
      case 'hasProviderApiKey':
      case 'hasCloudAiConsent':
      case 'hasProviderConsent':
        return false;
      case 'getSelectedReplyProvider':
        return 'groq';
      case 'getProviderModel':
      case 'getProviderBaseUrl':
        return null;
      case 'getGeminiApiKey':
        return null;
      case 'saveGeminiApiKey':
      case 'clearGeminiApiKey':
      case 'saveProviderApiKey':
      case 'clearProviderApiKey':
      case 'setSelectedReplyProvider':
      case 'setProviderModel':
      case 'setProviderBaseUrl':
      case 'setProviderConsent':
      case 'setCloudAiConsent':
        return null;
      case 'openExternalUrl':
        return true;
      default:
        throw MissingPluginException('Unmocked method: ${call.method}');
    }
  });

  messenger.setMockMethodCallHandler(_notificationEvents, (call) async => null);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(installNativeChannelMocks);

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_notificationMethods, null);
    messenger.setMockMethodCallHandler(_notificationEvents, null);
  });

  NotificationItem sample({
    String app = 'WhatsApp',
    String packageName = 'com.whatsapp',
    String title = 'Message',
    String content = 'Are you free to meet today?',
    bool canReply = true,
  }) {
    return NotificationItem(
      key: 'sample-key',
      packageName: packageName,
      appName: app,
      title: title,
      content: content,
      postedAt: DateTime.now().millisecondsSinceEpoch,
      canReply: canReply,
    );
  }

  test('classifies finance security alerts as high priority', () {
    final result = NotificationClassifier.classify(sample(
      app: 'Bank',
      packageName: 'com.example.bank',
      title: 'Security alert',
      content: 'Suspicious activity detected on your account.',
      canReply: false,
    ));
    expect(result.category, 'Finance');
    expect(result.priority, NotificationPriority.high);
  });

  test('classifies news app notifications as News', () {
    final result = NotificationClassifier.classify(sample(
      app: 'Google News',
      packageName: 'com.google.android.apps.magazines',
      title: 'Headline',
      content: 'A report from today.',
      canReply: false,
    ));
    expect(result.category, 'News');
  });

  test('classifies promotional content as low priority', () {
    final result = NotificationClassifier.classify(sample(
      app: 'Shopping',
      packageName: 'com.example.shopping',
      title: 'Special offer',
      content: 'Get a discount with this coupon.',
      canReply: false,
    ));
    expect(result.priority, NotificationPriority.low);
  });

  test('reply policy excludes delivery and system notifications', () {
    expect(
      SmartReplyAvailabilityPolicy.isEligible(sample(
        app: 'Swiggy',
        packageName: 'com.swiggy.android',
        title: 'Out for delivery',
        content: 'Your order is arriving soon.',
        canReply: true,
      )),
      isFalse,
    );
    expect(
      SmartReplyAvailabilityPolicy.isEligible(sample(
        app: 'Android System',
        packageName: 'com.android.systemui',
        title: 'Battery low',
        content: 'Connect your charger.',
        canReply: true,
      )),
      isFalse,
    );
  });

  test('reply policy permits conversational communication notifications', () {
    expect(
      SmartReplyAvailabilityPolicy.isEligible(sample(
        app: 'WhatsApp',
        packageName: 'com.whatsapp',
        title: 'Asha',
        content: 'Are you free to meet today?',
      )),
      isTrue,
    );
  });


  test('deduplicates identical listener callbacks close together', () {
    final first = NotificationItem(
      key: 'same-key',
      packageName: 'com.whatsapp',
      appName: 'WhatsApp',
      title: 'Rims',
      content: 'Hello',
      postedAt: 10000,
      canReply: true,
    );
    final duplicate = NotificationItem(
      key: 'same-key',
      packageName: 'com.whatsapp',
      appName: 'WhatsApp',
      title: 'Rims',
      content: 'Hello',
      postedAt: 11200,
      canReply: true,
    );
    expect(deduplicateNotifications([first, duplicate]), hasLength(1));
    expect(deduplicateNotifications([first, duplicate]).single.key, 'same-key');
    expect(deduplicateNotifications([first, duplicate]).single.postedAt, 11200);
  });

  test('preserves separate messages with identical text', () {
    final first = NotificationItem(
      key: 'key-1',
      packageName: 'com.whatsapp',
      appName: 'WhatsApp',
      title: 'Rims',
      content: 'Hello',
      postedAt: 10000,
      canReply: true,
    );
    final later = NotificationItem(
      key: 'key-2',
      packageName: 'com.whatsapp',
      appName: 'WhatsApp',
      title: 'Rims',
      content: 'Hello',
      postedAt: 11200,
      canReply: true,
    );
    expect(deduplicateNotifications([first, later]), hasLength(2));
  });

  test('redacts common identifiers before cloud AI requests', () {
    final clean = GeminiReplyService.sanitizeNotificationText(
      'Your OTP is 482913. Contact me at lalith@example.com or +91 9876543210.',
    );
    expect(clean, isNot(contains('482913')));
    expect(clean, isNot(contains('lalith@example.com')));
    expect(clean, isNot(contains('9876543210')));
    expect(clean, contains('[redacted'));
    final upiSafe = GeminiReplyService.sanitizeNotificationText(
      'Pay kartheek@okaxis now',
    );
    expect(upiSafe, isNot(contains('kartheek@okaxis')));
  });

  test('cloud AI blocks authentication secrets', () {
    expect(
      GeminiReplyService.containsSensitiveAuthenticationText(
        'Your OTP is 482913',
      ),
      isTrue,
    );
    expect(
      GeminiReplyService.containsSensitiveAuthenticationText(
        'Please share your UPI PIN',
      ),
      isTrue,
    );
    expect(
      GeminiReplyService.containsSensitiveAuthenticationText(
        'Are you free to meet today?',
      ),
      isFalse,
    );
  });

  testWidgets('smart reply is available when inline reply is unsupported',
      (tester) async {
    configureViewport(tester, width: 390, height: 844);
    final item = NotificationItem(
      key: 'no-inline-reply',
      packageName: 'com.example.chat',
      appName: 'Chat app',
      title: 'New message',
      content: 'Can we talk later?',
      postedAt: DateTime.now().millisecondsSinceEpoch,
      canReply: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: NotificationTile(
            item: item,
            onOpen: () {},
            onDismiss: () {},
            onSnooze: () {},
            onReply: () {},
          ),
        ),
      ),
    );

    expect(find.text('Smart reply'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone dashboard renders and inbox navigation works',
      (tester) async {
    configureViewport(tester, width: 390, height: 844);
    await tester.pumpWidget(const UnpingApp());
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('unping'), findsOneWidget);
    expect(find.text('Priority overview'), findsOneWidget);

    // On a phone, the Super Reply information card is below the main
    // dashboard section. Scroll to it before asserting that it is built.
    await tester.scrollUntilVisible(
      find.byType(SmartReplyInfoCard),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    expect(find.text('Super Reply'), findsOneWidget);
    expect(find.byType(SmartReplyInfoCard), findsOneWidget);
    expect(find.text('Connect your notifications'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Inbox').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Smart inbox'), findsOneWidget);
    expect(find.text('Your inbox is empty'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet landscape dashboard renders without overflow',
      (tester) async {
    configureViewport(tester, width: 1280, height: 800);
    await tester.pumpWidget(const UnpingApp());
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('unping'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Priority overview'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact phone dashboard renders without overflow',
      (tester) async {
    configureViewport(tester, width: 320, height: 640);
    await tester.pumpWidget(const UnpingApp());
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('unping'), findsOneWidget);
    expect(find.text('Priority overview'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
