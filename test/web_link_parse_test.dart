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

  group('عنوان التطبيق الشغال على الويب', () {
    test('بياخد مجلد الصفحة من غير hash ولا query', () {
      expect(
        webAppBaseUrlFrom(
          Uri.parse('https://h.github.io/messenger-web/preview/#/chat/c-1'),
        ),
        'https://h.github.io/messenger-web/preview/',
      );
      expect(
        webAppBaseUrlFrom(
          Uri.parse('https://h.github.io/messenger-web/?chat=c-1'),
        ),
        'https://h.github.io/messenger-web/',
      );
    });

    test('دومين مخصص على الجذر', () {
      expect(
        webAppBaseUrlFrom(Uri.parse('https://chat.example.com/#/chat/c-2')),
        'https://chat.example.com/',
      );
    });

    test('الرابط المبني من المسار الشغال بيرجع نفس المحادثة', () {
      final base = webAppBaseUrlFrom(
        Uri.parse('https://h.github.io/messenger-web/preview/#/chat/c-7'),
      );
      final link = webChatLink(base, 'c-7');
      expect(link, 'https://h.github.io/messenger-web/preview/?chat=c-7');
      expect(chatIdFromWebUrl(link), 'c-7');
    });

    test('الرابط مفيهوش # خالص والـid جوه الـquery', () {
      // بناء ٢٩٥ طلّع `…/messenger-web/?#?chat=<id>`: الـid وقع جوه الـhash
      // و`location.search` فضل فاضي. الحارس ده بيمنع رجوعه.
      for (final String url in <String>[
        'https://h.github.io/messenger-web/',
        'https://h.github.io/messenger-web/#/chat/c-1',
        'https://h.github.io/messenger-web/preview/#/',
        'https://h.github.io/messenger-web/preview/?chat=c-2',
        'https://chat.example.com/',
      ]) {
        final String link = webChatLink(webAppBaseUrlFrom(Uri.parse(url)), 'c-1');
        expect(link.contains('#'), isFalse, reason: 'فيه # في: $link');
        final Uri parsed = Uri.parse(link);
        expect(parsed.hasQuery, isTrue, reason: 'الـquery مش في مكانه: $link');
        expect(parsed.hasFragment, isFalse, reason: 'فيه fragment: $link');
        expect(parsed.queryParameters['chat'], 'c-1', reason: 'الـid مش في الـquery: $link');
      }
    });

    test('المسار من غير سلاش أخير بيفضل مجلد', () {
      expect(
        webAppBaseUrlFrom(Uri.parse('https://h.github.io/messenger-web/preview')),
        'https://h.github.io/messenger-web/preview/',
      );
      expect(
        webAppBaseUrlFrom(Uri.parse('https://h.github.io/messenger-web/index.html')),
        'https://h.github.io/messenger-web/',
      );
    });
  });

  group('بناء رابط المحادثة', () {
    test('بيضيف ?chat=<id> للدومين', () {
      expect(
        webChatLink('https://x.dev/app/', 'c-9'),
        'https://x.dev/app/?chat=c-9',
      );
    });

    test('بيضيف السلاش لو ناقص', () {
      expect(
        webChatLink('https://x.dev/app', 'c-9'),
        'https://x.dev/app/?chat=c-9',
      );
    });

    test('الرابط اللي بيتبني بيتقرا تاني بنفس الـid', () {
      final link = webChatLink('https://x.dev/app/', 'abc');
      expect(chatIdFromWebUrl(link), 'abc');
    });
  });
}
