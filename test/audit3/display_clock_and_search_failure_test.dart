// ساعة العرض المثبّتة + فشل البحث البعيد اللي كان بيختفي.
//
// ده فحص الانحدار للحاجتين اللي اتغيّرت في `lib`:
//
//   ١) فاصل اليوم في شاشة المحادثة كان بيتحسب بـ`DateTime.now()`، فاللقطة
//      المرجعية بتتغيّر مع تاريخ تشغيل الـCI. دلوقتي الشاشة بتقرا
//      `debugDisplayNow` (ساعة العرض في `lib/design/numerals.dart`)، والتست
//      بيثبّتها.
//
//   ٢) فشل بحث السيرفر في المحادثة كان `catch (_) {}`: النتايج المحلية
//      بتتعرض، وفشل حقيقي (RLS/ترحيل/TypeError) كان بيبان كأن البحث مالقاش
//      حاجة. دلوقتي بيتسجل مرة في الجلسة بتصنيف `chat.searchRemote` — والتصنيف
//      هو اللي بنضيفه؛ نص البحث والمعرّفات مش بيضيفهم الكود ده.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/errors/safe_call.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

/// رسالة واحدة بتاريخ ثابت: ٢٠ ديسمبر ٢٠٢٦، ١٠:٣٠.
ChatMessage _message({String content = 'رسالة واحدة'}) => ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: content,
      type: 'text',
      createdAt: DateTime(2026, 12, 20, 10, 30),
    );

FakeRepository _repo({String content = 'رسالة واحدة'}) => FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[_message(content: content)],
      },
    );

Future<void> _pumpChat(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(412, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// بحث السيرفر بيرمي بـ[searchError] بدل ما يرجّع نتايج.
class _SearchFailsRepository extends FakeRepository {
  _SearchFailsRepository({required this.searchError, required super.chats,
      required super.messages});

  final Object searchError;

  @override
  Future<List<ChatMessage>> searchMessages({
    required String chatId,
    required String query,
    int limit = 50,
  }) async {
    throw searchError;
  }
}

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.byTooltip('خيارات المحادثة').first);
  await tester.pumpAndSettle();
  // بند البحث في القائمة اسمه «بحث» (زي ما الشاشة بتكتبه).
  await tester.tap(find.text('بحث').last);
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String query) async {
  await _openSearch(tester);
  // حقل البحث بيعرف من الـhint؛ الكومبوزر عنده TextField كمان.
  await tester.enterText(
      find.widgetWithText(TextField, 'دوّر في الرسايل'), query);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

/// علامة صناعية: لو ظهرت في أي سطر تشخيص يبقى محتوى الخطأ بيتسرب.
const String _marker = 'MARKER-9f3a-never-report';

/// سطر التشخيص بتاع التصنيف [stage] من اللي اتطبع في الكونسول.
String _reportedLine(List<String> printed, String stage) => printed
    .firstWhere((String l) => l.contains('[$stage]'), orElse: () => '');

/// بيمسك اللي `recordOncePerSession` بيطبعوه في الديبج — وده نفس كائن
/// الخطأ اللي بيتبعت لـ`CrashReporting.record`.
List<String> _captureDebugPrint() {
  final List<String> printed = <String>[];
  final void Function(String? message, {int? wrapWidth}) original =
      debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) printed.add(message);
  };
  addTearDown(() => debugPrint = original);
  return printed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetOncePerSession();
  });

  tearDown(() => debugDisplayNow = null);

  group('ساعة العرض في فاصل اليوم', () {
    testWidgets('٢٤ ديسمبر: الرسالة بتاعة ٢٠ ديسمبر تطلع باسم اليوم',
        (WidgetTester tester) async {
      debugDisplayNow = DateTime(2026, 12, 24, 20, 0);
      await _pumpChat(tester, _repo());
      // ٤ أيام قبل المرجع ⟹ اسم اليوم (الأحد). قبل الفيكس كان الفاصل بيتبع
      // ساعة الجهاز، فالنص ده كان بيتغيّر كل يوم.
      expect(find.text('الأحد'), findsOneWidget);
    });

    testWidgets('٢٧ ديسمبر: نفس الرسالة تطلع بالتاريخ الكامل',
        (WidgetTester tester) async {
      debugDisplayNow = DateTime(2026, 12, 27, 20, 0);
      await _pumpChat(tester, _repo());
      // ٧ أيام ⟹ التاريخ، مش اسم اليوم.
      expect(find.text('٢٠ ديسمبر ٢٠٢٦'), findsOneWidget);
    });

    test('dayLabel بياخد الساعة المثبّتة افتراضيًا', () {
      debugDisplayNow = DateTime(2026, 12, 24, 20, 0);
      expect(Ar.dayLabel(DateTime(2026, 12, 24, 9, 0)), 'اليوم');
      debugDisplayNow = DateTime(2026, 12, 31, 20, 0);
      expect(Ar.dayLabel(DateTime(2026, 12, 24, 9, 0)), '٢٤ ديسمبر ٢٠٢٦');
    });
  });

  group('فشل بحث السيرفر', () {
    testWidgets('خطأ حقيقي: بيتسجل، والنتايج المحلية بتفضل معروضة',
        (WidgetTester tester) async {
      final List<String> printed = _captureDebugPrint();
      final FakeRepository repo = _SearchFailsRepository(
        searchError: StateError('$_marker في نص الخطأ'),
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[_message(content: 'عقد الإيجار')],
        },
      );
      await _pumpChat(tester, repo);
      await _search(tester, 'عقد');

      // النتيجة المحلية لسه معروضة: الفشل مش بيوقف الشاشة.
      expect(find.text('${Ar.number(1)} من ${Ar.number(1)}'), findsOneWidget,
          reason: 'النتيجة المحلية لازم تفضل معروضة');
      // بس الفشل بقى مرئي في التشخيص بدل ما يبان «مفيش نتايج».
      expect(reportedThisSession('chat.searchRemote'), isTrue);
      // واللي وصل للتشخيص تصنيف مغلق: العلامة الصناعية ما وصلتش، والـstack
      // كمان (اللي بيطبع هنا هو نفس الكائن اللي بيتبعت للتقرير).
      final String line = _reportedLine(printed, 'chat.searchRemote');
      expect(line, contains('type'));
      expect(line, isNot(contains(_marker)));
      // مؤقت تحديد النتيجة بيفضل شغال بعد الفحص؛ بنستناه بدل ما يقع
      // «A Timer is still pending».
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('نت مقطوع: مفيش تقرير (المستخدم شايف إنه أوفلاين)',
        (WidgetTester tester) async {
      final List<String> printed = _captureDebugPrint();
      final FakeRepository repo = _SearchFailsRepository(
        searchError: const SocketException('no route'),
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[_message(content: 'عقد الإيجار')],
        },
      );
      await _pumpChat(tester, repo);
      await _search(tester, 'عقد');

      expect(reportedThisSession('chat.searchRemote'), isFalse,
          reason: 'انقطاع النت مش عطل يستاهل تقرير');
      expect(_reportedLine(printed, 'chat.searchRemote'), isEmpty);
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
