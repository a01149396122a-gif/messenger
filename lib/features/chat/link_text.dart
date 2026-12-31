/// تقسيم نص الرسالة إلى مقاطع: روابط وغير روابط.
///
/// الرسالة كانت بتتعرض نص عادي بالكامل، فأي لينك بيتبعت جوه شات بيفضل حروف
/// مش قابلة للدوس. الدالة دي هي الطبقة اللي بتقرر **فين** اللينك في النص،
/// من غير أي واجهة — عشان تتست لوحدها قبل ما تتوصل بالفقاعة.
///
/// المبدأ: بنتعرف على الشكلين اللي الناس بتكتب بيهم فعلًا (`https://`،
/// `http://`، `www.`) وبنقف عند أول مسافة. مش بنحاول نتعرف على الدومينات
/// المجردة (`example.com`) عشان ما نلوّنش كلام عادي بالغلط.
library;

/// مقطع من نص الرسالة: إما لينك أو نص.
class LinkRun {
  const LinkRun(this.text, {this.isLink = false});

  final String text;
  final bool isLink;

  /// نص اللينك للعرض على الشاشة — مش نفس [text] اللي بيتفتح.
  ///
  /// محرّك تخطيط النص في فلاتر بيسمح بكسر السطر بعد `/`، فـ`https://`
  /// كانت بتنتهي وحدها وباقي اللينك ينزل سطر جديد. بنحط **WORD JOINER**
  /// (U+2060) بعد `://` فيقفل فرصة الكسر عند النقطة دي بس، ويسيبها
  /// متاحة عند `/` و`.` جوّه الـpath زي ما المستخدم متوقع.
  ///
  /// الحرف ده للعرض بس: [text] اللي بيتفتح في المتصفح بيفضل نضيف.
  String get displayText {
    if (!isLink) return text;
    final int scheme = text.indexOf('://');
    if (scheme < 0) return text;
    final int at = scheme + 3;
    return '${text.substring(0, at)}\u2060${text.substring(at)}';
  }

  @override
  String toString() => '${isLink ? 'link' : 'text'}($text)';
}

/// علامات الترقيم اللي بتلزق في آخر اللينك وهي مش جزء منه: «شوف ده
/// https://x.com/a.» النقطة في الآخر بتاعة الجملة مش اللينك.
const String _trailingPunctuation = '.,!?;:)]}\u00bb\u201d\'"\u060c\u061b\u061f';

/// آخر اللينك: نقص علامات الترقيم الزايدة من آخره.
String _trimLinkTail(String link) {
  int end = link.length;
  while (end > 0 && _trailingPunctuation.contains(link[end - 1])) {
    end--;
  }
  // قوس مقفول من غير فاتح جوه اللينك = جزء من الجملة.
  return link.substring(0, end);
}

final RegExp _linkStart = RegExp(r'https?://|www\.', caseSensitive: false);

/// بيقسّم [text] لمقاطع بالترتيب. النص اللي مافيهوش لينك بيرجع مقطع واحد.
List<LinkRun> splitLinks(String text) {
  if (text.isEmpty) return const <LinkRun>[];
  final List<LinkRun> runs = <LinkRun>[];
  int index = 0;
  while (index < text.length) {
    final RegExpMatch? match = _linkStart.firstMatch(text.substring(index));
    if (match == null) {
      runs.add(LinkRun(text.substring(index)));
      break;
    }
    final int start = index + match.start;
    if (start > index) {
      runs.add(LinkRun(text.substring(index, start)));
    }
    // اللينك بيمتد لحد أول مسافة أو سطر جديد.
    int end = start;
    while (end < text.length && !_isBreak(text[end])) {
      end++;
    }
    final String raw = text.substring(start, end);
    final String link = _trimLinkTail(raw);
    runs.add(LinkRun(link, isLink: true));
    index = start + link.length;
    if (index < end) {
      // اللي اتقص من آخر اللينك (نقطة/قوس) بيرجع نص عادي.
      runs.add(LinkRun(text.substring(index, end)));
      index = end;
    }
  }
  return runs;
}

bool _isBreak(String ch) => ch == ' ' || ch == '\n' || ch == '\t' || ch == '\r';

/// فاصل صفري العرض: بيسمح للسطر ينكسر عنده من غير ما يبان في النص.
const String _softBreak = '\u200B';

/// `word joiner`: بيمنع الكسر بين الحرفين اللي حواليه (عكس الفاصل الصفري).
const String _noBreak = '\u2060';

/// نص اللينك جاهز للعرض بحيث السطر ينكسر في مكان معقول.
///
/// المشكلة: `Text` بيعتبر `//` نقطة كسر، فلينك طويل كان بيطلع
/// `https://` في سطر و`example.com/page` في السطر اللي بعده. الفواصل
/// الصفرية عند `/` و`.` بتخلّي الكسر يحصل جوه المسار بدل ما يحصل بعد
/// الـscheme — والـscheme نفسه بيفضل ملزوق (مفيش فاصل جوه `https://`).
///
/// النص ده للعرض بس: الفتح والقصة بيستخدموا [LinkRun.text] الأصلي.
String breakableLinkText(String link) {
  if (link.isEmpty) return link;
  // بداية الجزء اللي يجوز نكسر فيه: بعد الـscheme أو بعد `www.`.
  int start;
  final int scheme = link.indexOf('://');
  if (scheme >= 0) {
    start = scheme + 3;
  } else if (link.toLowerCase().startsWith('www.')) {
    start = 4;
  } else {
    start = 0;
  }
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < link.length; i++) {
    final String ch = link[i];
    out.write(ch);
    if (i < start) {
      // جوه الـscheme: `word joiner` بين كل حرفين. `//` في `https://`
      // نقطة كسر في قواعد لف السطور، والفاصل الصفري **بيضيف** نقطة كسر
      // مش بيشيلها — الـword joiner هو اللي بيمنعها.
      if (i < start - 1) out.write(_noBreak);
    } else if (i < link.length - 1 && (ch == '/' || ch == '.')) {
      out.write(_softBreak);
    }
  }
  return out.toString();
}
