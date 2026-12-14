import 'package:flutter_test/flutter_test.dart';
import 'package:unping/core/ai/gemini_reply_service.dart';
import 'package:unping/core/notifications/notification_bridge.dart';

void main() {
  group('Super Reply privacy filters', () {
    test('does not block harmless pin-the-message wording', () {
      expect(GeminiReplyService.containsSensitiveAuthenticationText('Please pin the message.'), isFalse);
    });

    test('blocks requests to share a PIN or password', () {
      expect(GeminiReplyService.containsSensitiveAuthenticationText('Please share your UPI PIN.'), isTrue);
      expect(GeminiReplyService.containsSensitiveAuthenticationText('Send me your password.'), isTrue);
    });

    test('redacts email addresses and long numeric identifiers', () {
      final result = GeminiReplyService.sanitizeNotificationText('Contact me at person@example.com. Card 4111 1111 1111 1111.');
      expect(result, isNot(contains('person@example.com')));
      expect(result, isNot(contains('4111 1111 1111 1111')));
    });

    test('keeps short years, times and amounts', () {
      final result = GeminiReplyService.sanitizeNotificationText('Meeting in 2026 at 10:30 for ₹500.');
      expect(result, contains('2026'));
      expect(result, contains('10:30'));
      expect(result, contains('₹500'));
    });
  });

  group('Gemini response parsing', () {
    test('parses valid JSON reply candidates', () {
      final replies = GeminiProvider.parseResponse({
        'candidates': [
          {
            'finishReason': 'STOP',
            'content': {
              'parts': [
                {'text': '{"replies":["Thanks!","I will check."]}'}
              ]
            }
          }
        ]
      });
      expect(replies, ['Thanks!', 'I will check.']);
    });

    test('reports safety blocks distinctly', () {
      expect(
        () => GeminiProvider.parseResponse({
          'promptFeedback': {'blockReason': 'SAFETY'},
          'candidates': [],
        }),
        throwsA(isA<ReplyGenerationException>()),
      );
    });

    test('reports max-token truncation distinctly', () {
      expect(
        () => GeminiProvider.parseResponse({
          'candidates': [{'finishReason': 'MAX_TOKENS', 'content': {'parts': []}}],
        }),
        throwsA(isA<ReplyGenerationException>()),
      );
    });

    test('reports empty candidates and malformed JSON', () {
      expect(
        () => GeminiProvider.parseResponse({'candidates': []}),
        throwsA(isA<ReplyGenerationException>()),
      );
      expect(
        () => GeminiProvider.parseResponse({
          'candidates': [
            {'finishReason': 'STOP', 'content': {'parts': [{'text': 'not json'}]}},
          ],
        }),
        throwsA(isA<ReplyGenerationException>()),
      );
    });
  });

  group('Native inline reply result', () {
    test('recognizes a submitted reply action', () {
      final result = InlineReplyResult.fromMap({
        'submitted': true,
        'status': 'submitted',
        'message': 'Reply submitted.',
      });
      expect(result.submitted, isTrue);
      expect(result.status, 'submitted');
    });

    test('keeps a useful fallback reason when action is unavailable', () {
      final result = InlineReplyResult.fromMap({
        'submitted': false,
        'status': 'no_reply_action',
        'message': 'The source app did not expose a reply action.',
      });
      expect(result.submitted, isFalse);
      expect(result.status, 'no_reply_action');
      expect(result.message, contains('did not expose'));
    });
  });

  group('Offline reply fallback', () {
    test('returns three suggestions when offline', () {
      const item = NotificationItem(
        key: 'test',
        packageName: 'com.example',
        appName: 'Example',
        title: 'Hello',
        content: 'Are you available?',
        postedAt: 0,
        canReply: false,
      );
      expect(const OfflineTemplateProvider().generate(item), hasLength(3));
    });
  });
}
