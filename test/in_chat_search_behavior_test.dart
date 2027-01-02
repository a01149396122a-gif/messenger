// بحث المحادثة المتقدم: كل فلتر بيقلّل النتائج فعلًا، والتنقل بين النتائج
// بيغيّر الرسالة اللي على الشاشة (مش شيبس بترسم بس).
//
// الفلاتر نفسها في `chat_search_bar.dart` (شيبس مشتركة)، واللي بيتقاس هنا
// هو الشات الحقيقي: الضغط على الشيبس بيعيد البحث، والعدّاد بيتغيّر، والسهمين
// بينقلوا الفقاعة المحددة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _m(
  String id,
  int seq,
  String from,
  String text,
  String type,
  Duration ago, {
  Map<String, dynamic>? metadata,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: from,
      content: text,
      type: type,
      createdAt: DateTime.now().subtract(ago),
      metadata: metadata,
    );

Map<String, dynamic> _media(String name, String mime) => <String, dynamic>{
      'path': 'chat-media/chat-1/me/$name',
      'name': name,
      'mime': mime,
      'size': 1024,
    };

/// الرسايل كلها فيها «الشغل» أو لأ — عشان الفلترة تتقاس على مجموعة معروفة.
List<ChatMessage> _fixture() => <ChatMessage>[
      _m('t1', 1, 'friend', 'اهلا بيك في الشغل', 'text',
          const Duration(days: 40)),
      _m('t2', 2, 'me', 'الاجتماع بكرة', 'text', const Duration(days: 20)),
      _m('im', 3, 'friend', 'صورة من الرحلة', 'image', const Duration(days: 3),
          metadata: _media('a.jpg', 'image/jpeg')),
      _m('vid', 4, 'me', 'فيديو الشغل', 'file', const Duration(days: 2),
          metadata: _media('v.mp4', 'video/mp4')),
      _m('voice', 5, 'friend', 'رسالة صوتية', 'voice', const Duration(hours: 5),
          metadata: _media('a.m4a', 'audio/mp4')),
      _m('doc', 6, 'me', 'عقد الشغل', 'file', const Duration(hours: 3),
          metadata: _media('d.pdf', 'application/pdf')),
      _m('link', 7, 'friend', 'لينك الشغل https://example.com/x', 'text',
          const Duration(hours: 2)),
      // «النهاردة» = دلوقتي بالظبط: دايمًا في اليوم الحالي (ففلتر «تاريخ»
      // بيطلعها) ودايمًا الأحدث (فترتيب نتايج البحث ثابت). قبل كده كانت
      // «قبل ساعة»، ولو التست اشتغل بين ١٢ و١ بالليل بتقع في اليوم اللي
      // فات والاختبار بيفشل حسب ساعة التشغيل.
      ChatMessage(
        id: 'today',
        chatId: 'chat-1',
        seq: 8,
        senderId: 'me',
        content: 'الشغل النهاردة',
        type: 'text',
        createdAt: DateTime.now(),
      ),
    ];

/// مش pumpAndSettle: فقاعات الصور/الفيديو بتعمل شيمر بيلف للأبد في الاختبار.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

/// سكون قصير: التحديد بيفضل شغّال ٦٠٠ مللي بس بعد القفزة.
Future<void> _settleShort(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// يقفل البحث وينضّف مؤقتاته قبل ما الاختبار يخلص.
Future<void> _finish(WidgetTester tester) async {
  final Finder close = find.byTooltip('إغلاق البحث');
  if (close.evaluate().isNotEmpty) {
    await tester.tap(close.first);
    await _settle(tester);
  }
  await tester.pump(const Duration(seconds: 7));
  await _settle(tester);
}

Future<FakeRepository> _openChat(WidgetTester tester) async {
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{'chat-1': _fixture()},
  );
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
  ));
  await _settle(tester);
  // سنيك-بار «مفيش نت» وتلميح التسجيل بيقعدوا فوق الكومبوزر.
  await tester.pump(const Duration(seconds: 6));
  await _settle(tester);
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await _settle(tester);
  }
  return repo;
}

Finder get _searchField => find.descendant(
      of: find.byType(ChatSearchBar),
      matching: find.byType(TextField),
    );

/// «٣ من ١٧» من شريط البحث، أو «مفيش نتايج».
String _counter(WidgetTester tester) {
  final Iterable<Element> all = find
      .descendant(of: find.byType(ChatSearchBar), matching: find.byType(Text))
      .evaluate();
  for (final Element e in all) {
    final String? data = (e.widget as Text).data;
    if (data != null && (data.contains('من ') || data.contains('نتايج'))) {
      return data;
    }
  }
  return 'none';
}

/// الفقاعة اللي عليها حلقة التحديد، ونصّها (لو ليها نص).
List<String> _highlighted(WidgetTester tester) {
  // الحلقة بتترسم كـboxShadow بـspreadRadius (chat_screen.dart:10086-10093)،
  // وظلال الكروت بتترسم بـblurRadius وspread = صفر. الفلتر على spread
  // بيمنع أي ظل تاني إنه يتحسب «تحديد نتيجة».
  final Finder rings = find.byWidgetPredicate((Widget w) {
    if (w is! Container || w.decoration is! BoxDecoration) return false;
    final List<BoxShadow>? shadows = (w.decoration! as BoxDecoration).boxShadow;
    return shadows != null && shadows.any((BoxShadow s) => s.spreadRadius > 0);
  });
  final List<String> out = <String>[];
  for (final Element e in rings.evaluate()) {
    final List<String> texts = <String>[];
    void walk(Element el) {
      el.visitChildren(walk);
      final Widget w = el.widget;
      if (w is Text && (w.data ?? '').isNotEmpty) texts.add(w.data!);
      // نص الفقاعة بيتعرض بـRichText (تظليل كلمة البحث جوه النص)، مش Text.
      if (w is RichText) {
        final String plain = w.text.toPlainText();
        if (plain.isNotEmpty) texts.add(plain);
      }
    }

    walk(e);
    out.add(texts.join('|'));
  }
  return out;
}

bool _highlightedContains(WidgetTester tester, String needle) =>
    _highlighted(tester).any((String t) => t.contains(needle));

/// البحث بيتفتح من ⋮ «خيارات المحادثة» → «بحث في المحادثة»
/// (chat_screen.dart:11950، القيمة 'search' → `_enterSearchMode`). التولتيب
/// القديم «دوّر في المحادثة» بقى جوّه شيت الرسايل القديم بس، مش في الهيدر.
Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.byTooltip('خيارات المحادثة').first);
  await _settle(tester);
  await tester.tap(find.text('بحث').last);
  await _settle(tester);
}

Future<void> _query(WidgetTester tester, String text) async {
  await tester.enterText(_searchField, text);
  // الشريط بيستنى ٣٥٠ مللي قبل ما يبحث، والتحديد بيفضل ٦٠٠ مللي بعده —
  // فمينفعش نستنى كتير ولا هنلاقي الحلقة.
  await tester.pump(const Duration(milliseconds: 400));
  await _settleShort(tester);
}

Future<void> _tapChip(WidgetTester tester, String label) async {
  final Finder chip = find.widgetWithText(ChoiceChip, label);
  expect(chip, findsWidgets, reason: 'شيبس «$label» مش موجود');
  await tester.tap(chip.first);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('سطح البحث معتم ونتائج الشات مقصوصة تحته', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);

    final Finder chrome =
        find.byKey(const ValueKey<String>('chat-search-chrome'));
    final Finder results =
        find.byKey(const ValueKey<String>('chat-results-clip'));
    expect(find.byKey(const Key('chat-search-hint')), findsOneWidget);
    expect(chrome, findsOneWidget);
    expect(results, findsOneWidget);
    expect(tester.getRect(results).top,
        greaterThanOrEqualTo(tester.getRect(chrome).bottom));

    await _query(tester, 'الشغل');
    expect(_counter(tester), '١ من ٥');
    expect(tester.getRect(results).top,
        greaterThanOrEqualTo(tester.getRect(chrome).bottom));
    expect(tester.takeException(), isNull);
    await _finish(tester);
  });

  testWidgets('فلتر النوع بيقلّل النتائج فعلًا', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'الشغل');
    expect(_counter(tester), '١ من ٥',
        reason: '«الشغل» في ٥ رسايل: تلات نصوص، فيديو، ومستند');

    await _tapChip(tester, 'نص');
    expect(_counter(tester), '١ من ٣',
        reason: 'النص بس: القديمة واللينك والنهاردة');

    await _tapChip(tester, 'فيديو');
    expect(_counter(tester), '١ من ١', reason: 'فيديو واحد');

    await _tapChip(tester, 'صور');
    expect(_counter(tester), 'مفيش نتايج',
        reason: 'الصورة موجودة بس نصها مش فيه «الشغل»');

    await _tapChip(tester, 'صوت');
    expect(_counter(tester), 'مفيش نتايج');

    await _tapChip(tester, 'ملفات');
    expect(_counter(tester), '١ من ١', reason: 'المستند مش فيديو');

    await _tapChip(tester, 'روابط');
    expect(_counter(tester), '١ من ١', reason: 'رسالة فيها لينك واحدة');

    await _tapChip(tester, 'الكل');
    expect(_counter(tester), '١ من ٥', reason: '«الكل» بترجّع كل حاجة');
    await _finish(tester);
  });

  testWidgets('فلتر المرسل بيختار رسايل شخص واحد', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'الشغل');

    await _tapChip(tester, 'انت');
    expect(_counter(tester), '١ من ٣',
        reason: 'رسايل «انت» اللي فيها «الشغل»: الفيديو والمستند والنهاردة');

    await _tapChip(tester, 'سارة');
    expect(_counter(tester), '١ من ٢', reason: 'رسايل سارة: القديمة واللينك');

    await _tapChip(tester, 'من أي حد');
    expect(_counter(tester), '١ من ٥');
    await _finish(tester);
  });

  testWidgets('فلتر الوقت بيقصّ الرسايل القديمة', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'الشغل');

    final DateTime now = DateTime.now();
    int since(Duration d) => _fixture()
        .where((ChatMessage m) =>
            m.content.contains('الشغل') &&
            !m.createdAt.toLocal().isBefore(now.subtract(d)))
        .length;

    await _tapChip(tester, 'اليوم');
    expect(
        _counter(tester), '١ من ${Ar.number(since(const Duration(days: 1)))}',
        reason: '«اليوم» = آخر ٢٤ ساعة');

    await _tapChip(tester, '٧ أيام');
    expect(
        _counter(tester), '١ من ${Ar.number(since(const Duration(days: 7)))}',
        reason: 'الفيديو (يومين) داخل');

    await _tapChip(tester, '٣٠ يوم');
    expect(
        _counter(tester), '١ من ${Ar.number(since(const Duration(days: 30)))}',
        reason: 'رسالة الأربعين يوم لسه برّه');

    await _tapChip(tester, 'أي وقت');
    expect(_counter(tester), '١ من ٥');
    await _finish(tester);
  });

  testWidgets('يوم محدد بالتقويم: رسايل اليوم ده بس', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'الشغل');

    final Finder dateChip = find.widgetWithText(ChoiceChip, 'تاريخ');
    expect(dateChip, findsOneWidget, reason: 'فلتر «تاريخ» مش موجود');
    await tester.tap(dateChip);
    await _settle(tester);

    // التقويم بيفتح على النهاردة؛ بنأكد من غير ما نغيّر اليوم.
    final Finder confirm = find.byType(TextButton);
    expect(confirm, findsWidgets, reason: 'حوار التاريخ مفتحش');
    await tester.tap(confirm.last);
    await _settle(tester);

    final DateTime today = DateTime.now();
    final int onDay = _fixture().where((ChatMessage m) {
      final DateTime local = m.createdAt.toLocal();
      return m.content.contains('الشغل') &&
          local.year == today.year &&
          local.month == today.month &&
          local.day == today.day;
    }).length;
    expect(_counter(tester), '١ من ${Ar.number(onDay)}',
        reason: 'رسايل النهاردة بس (فلتر يوم بالتقويم)');
    expect(find.widgetWithText(InputChip, 'تاريخ'), findsNothing,
        reason: 'بعد الاختيار الشيبس بيبقى فيه اليوم مش كلمة «تاريخ»');

    // × بيمسح الفلتر ويرجّع كل النتايج.
    await tester.tap(find.byTooltip('شيل اليوم'));
    await _settle(tester);
    expect(_counter(tester), '١ من ٥');
    expect(find.widgetWithText(ChoiceChip, 'تاريخ'), findsOneWidget);
    await _finish(tester);
  });

  testWidgets('السهمين بينقلوا بين النتايج والفقاعة المحددة بتتغيّر',
      (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'الشغل');
    expect(_counter(tester), '١ من ٥');
    // `_jumpToSeq` غير متزامنة (chat_screen.dart:3033) فالفقاعة مش مبنية في
    // نفس الفريم اللي العدّاد بيتغيّر فيه، والحلقة نفسها بتعيش
    // `highlightHold` = ٦٠٠ms بس بعد ما تتحط (chat_screen.dart:3126-3131).
    // فالانتظار الثابت إما بيسبق الحلقة أو بيعدّيها. بنقدّم فريمات صغيرة
    // ونسجّل أول ما تظهر.
    List<String> first = <String>[];
    for (var i = 0; i < 20 && first.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      first = _highlighted(tester);
    }
    expect(first.any((String t) => t.contains('الشغل النهاردة')), isTrue,
        reason: 'أول نتيجة (الأحدث) هي اللي بتتحدد');

    await tester.tap(find.byTooltip('النتيجة اللي تحت').first);
    await _settleShort(tester);
    expect(_counter(tester), '٢ من ٥');
    final List<String> second = _highlighted(tester);
    expect(second, isNot(equals(first)),
        reason: 'السهم نزّل التحديد على رسالة تانية');
    expect(second.any((String t) => t.contains('لينك الشغل')), isTrue,
        reason: 'التانية في الترتيب هي اللينك');

    await tester.tap(find.byTooltip('النتيجة اللي تحت').first);
    await _settleShort(tester);
    expect(_counter(tester), '٣ من ٥');
    expect(_highlighted(tester), isNot(equals(second)),
        reason: 'التحديد مشي من الرسالة اللي قبلها');

    await tester.tap(find.byTooltip('النتيجة اللي تحت').first);
    await _settleShort(tester);
    expect(_counter(tester), '٤ من ٥');

    await tester.tap(find.byTooltip('النتيجة اللي فوق').first);
    await _settleShort(tester);
    expect(_counter(tester), '٣ من ٥', reason: 'السهم التاني بيرجع لورا');
    await _finish(tester);
  });

  group('ChatSearchDayFilter', () {
    ChatMessage at(String id, DateTime when) => ChatMessage(
          id: id,
          chatId: 'c',
          seq: 1,
          senderId: 's',
          content: 'نص',
          type: 'text',
          createdAt: when,
        );

    test('بيسيب يوم واحد بالتقويم، مش آخر كام يوم', () {
      final DateTime day = DateTime(2026, 12, 20, 9);
      const ChatSearchDayFilter filter = ChatSearchDayFilter(day: null);
      expect(filter.matches(at('a', day)), isTrue,
          reason: 'من غير يوم محدد مفيش قص');

      final ChatSearchDayFilter one =
          ChatSearchDayFilter(day: DateTime(2026, 12, 20));
      expect(one.matches(at('a', DateTime(2026, 12, 20, 23, 59))), isTrue);
      expect(one.matches(at('b', DateTime(2026, 12, 21, 0, 1))), isFalse,
          reason: 'اليوم اللي بعده برّه');
      expect(one.matches(at('c', DateTime(2026, 12, 19, 23, 59))), isFalse,
          reason: 'اليوم اللي قبله برّه');
    });

    test('النوع والمرسل لسه شغالين مع اليوم', () {
      final ChatSearchDayFilter filter = ChatSearchDayFilter(
        type: 'image',
        senderId: 'friend',
        day: DateTime(2026, 12, 20),
      );
      final ChatMessage img = ChatMessage(
        id: 'i',
        chatId: 'c',
        seq: 2,
        senderId: 'friend',
        content: 'صورة',
        type: 'image',
        createdAt: DateTime(2026, 12, 20, 10),
        metadata: <String, dynamic>{'mime': 'image/jpeg', 'path': 'p'},
      );
      expect(filter.matches(img), isTrue);
      expect(filter.matches(at('t', DateTime(2026, 12, 20, 10))), isFalse,
          reason: 'نص مش صورة');
    });
  });

  // CHAT-023 + BUILD-016.
  //
  // CHAT-023: سطر «البحث عن رسائل في الدردشة مع ...» والفقاعات كانوا
  // مرسومين فوق بعض في شات مفيهوش شريط «الرسائل تختفي بعد ...». البند ده
  // كان مخفي على 346 لأن الشريط المعتم كان بيغطي التراكب، فالتست ده بيفتح
  // شات عادي (مفيش شريط اختفاء) ويواسي الهندسة: طبقة البحث معتمة وقايمة
  // النتايج بتبدأ تحتها.
  //
  // BUILD-016: اللقطة اللي اسمها «نتايج البحث» كانت بتصور شاشة فاضية. هنا
  // بنتأكد إن البحث بيرجّع نتيجة فعلية متظللة، مش شاشة فاضية.
  testWidgets('نتايج البحث بتبدأ تحت شريط البحث ومن غير تراكب',
      (WidgetTester tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'الشغل');

    expect(_counter(tester), isNot('none'),
        reason: 'البحث لازم يرجّع عدّاد نتايج مش يفضل فاضي');
    expect(_highlightedContains(tester, 'الشغل'), isTrue,
        reason: 'البحث لازم يظلّل نتيجة فعلية (BUILD-016)');

    final Finder chrome =
        find.byKey(const ValueKey<String>('chat-search-chrome'));
    expect(chrome, findsOneWidget, reason: 'طبقة البحث لازم تكون موجودة');
    final Rect chromeRect = tester.getRect(chrome);
    expect(chromeRect.height, greaterThan(0));

    // سطر الحالة (لو ظاهر) جزء من الطبقة المعتمة مش طبقة شفافة فوق القايمة.
    final Finder hint = find.byKey(const Key('chat-search-hint'));
    if (hint.evaluate().isNotEmpty) {
      final Rect hintRect = tester.getRect(hint);
      expect(hintRect.top, greaterThanOrEqualTo(chromeRect.top - 0.5));
      expect(hintRect.bottom, lessThanOrEqualTo(chromeRect.bottom + 0.5),
          reason: 'سطر الحالة لازم يقع جوه الطبقة المعتمة');
    }

    // قايمة النتايج مقطوعة تحت الطبقة: أول صف مش بيقدر يطلع فوقها.
    final Finder clip = find.byKey(const ValueKey<String>('chat-results-clip'));
    expect(clip, findsOneWidget);
    final Rect clipRect = tester.getRect(clip);
    expect(clipRect.top, greaterThanOrEqualTo(chromeRect.bottom - 0.5),
        reason: 'قايمة النتايج لازم تبدأ تحت شريط البحث بالظبط');

    await _finish(tester);
  });

  testWidgets('الشريحة الفاضية بتسمّي نفسها على الشاشة', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'ززززززز');
    expect(_counter(tester), 'مفيش نتايج');

    await _tapChip(tester, 'روابط');
    // اللي بيتقاس هنا اللي **مرسوم**، مش قايمة في الموديل: النص اللي
    // المستخدم شايفه تحت الشيبس.
    expect(find.text('مفيش روابط'), findsOneWidget,
        reason: 'سطر «مفيش» لازم يسمّي الشريحة المختارة');
    expect(find.text('لم يتم العثور على رسائل'), findsNothing,
        reason: 'النص العام مش بيقول للمستخدم إنه كان بيدوّر في الروابط بس');

    // والمحادثة نفسها لسه معروضة تحت الطبقة — ده تصميم البحث الجوّه
    // المحادثة (النتايج بتتظلّل في مكانها)، مش قايمة نتايج منفصلة.
    expect(find.byKey(const ValueKey<String>('chat-results-clip')),
        findsOneWidget);
    await _finish(tester);
  });

  testWidgets('التبديل بين الشرائط مابيسيبش نص الشريحة القديمة على الشاشة',
      (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    await _query(tester, 'ززززززز');

    await _tapChip(tester, 'صور');
    expect(find.text('مفيش صور'), findsOneWidget);
    await _tapChip(tester, 'فيديو');
    expect(find.text('مفيش فيديوهات'), findsOneWidget);
    expect(find.text('مفيش صور'), findsNothing,
        reason: 'نص الشريحة القديمة فضل مرسوم بعد التبديل');
    await _tapChip(tester, 'ملفات');
    expect(find.text('مفيش ملفات'), findsOneWidget);
    expect(find.text('مفيش فيديوهات'), findsNothing);
    await _finish(tester);
  });

  testWidgets('«روابط» بتعرض النتيجة الفعلية وتحددها', (tester) async {
    await _openChat(tester);
    await _openSearch(tester);
    // الشريحة الأول وبعدين البحث: حلقة التحديد بتفضل ٦٠٠ مللي بس بعد
    // القفزة، فلو سبناها لآخر خطوة في التست بتختفي قبل ما نقيسها.
    await _tapChip(tester, 'روابط');
    await _query(tester, 'الشغل');
    expect(_counter(tester), '١ من ١',
        reason: 'رسالة واحدة فيها «الشغل» ورابط');
    // الحلقة بتتحط على الفقاعة المختارة (chat_bubble_core.dart:348-362).
    // بنقيس وجودها ونصها، مش شكل اللينك جوه الفقاعة.
    expect(_highlighted(tester), isNotEmpty,
        reason: 'مفيش حلقة تحديد على أي فقاعة بعد البحث');
    expect(_highlightedContains(tester, 'الشغل'), isTrue,
        reason: 'الفقاعة المحددة لازم تكون رسالة «الشغل» اللي فيها الرابط');
    await _finish(tester);
  });
}
