import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/web_link_parse.dart';

/// روابط المحادثة على الويب: قراءة الـid من الرابط وبناء الرابط.
void main() {
  group('قراءة المحادثة من رابط ويب', () {
    test('hash: #/chat/<id>', () {
      expect(
        chatIdFromWebUrl('https://example.github.io/messenger-web/#/chat/c-1'),
        'c-1',
      );
    });

    test('hash من غير سلاش أول', () {
      expect(chatIdFromWebUrl('https://x.dev/app/#chat/c-2'), 'c-2');
    });

    test('query: ?chat=<id>', () {
      expect(chatIdFromWebUrl('https://x.dev/app/?chat=c-3'), 'c-3');
    });

    test('الـquery بيفوز على الـhash', () {
      expect(
        chatIdFromWebUrl('https://x.dev/app/?chat=c-4#/chat/c-5'),
        'c-4',
      );
    });

    test('رابط من غير محادثة = null', () {
      expect(chatIdFromWebUrl('https://x.dev/app/'), isNull);
      expect(chatIdFromWebUrl('https://x.dev/app/#/settings'), isNull);
      expect(chatIdFromWebUrl('https://x.dev/app/#/chat'), isNull);
      expect(chatIdFromWebUrl(''), isNull);
    });
  });

  group('بناء رابط المحادثة', () {
    test('بيضيف #/chat/<id> للدومين', () {
      expect(
        webChatLink('https://x.dev/app/', 'c-9'),
        'https://x.dev/app/#/chat/c-9',
      );
    });

    test('بيضيف السلاش لو ناقص', () {
      expect(
        webChatLink('https://x.dev/app', 'c-9'),
        'https://x.dev/app/#/chat/c-9',
      );
    });

    test('الرابط اللي بيتبني بيتقرا تاني بنفس الـid', () {
      final link = webChatLink('https://x.dev/app/', 'abc');
      expect(chatIdFromWebUrl(link), 'abc');
    });
  });
}
