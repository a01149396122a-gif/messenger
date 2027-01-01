// الإرسال والشبكة مقطوعة: الرسالة لازم يبقى لها أثر — فقاعة، حالة، وتخزين.
//
// الاختبار بيمسك المسارين اللي بيوصلوا للطابور: العلم إننا أوفلاين (بنحط
// في الطابور على طول)، والعلم بيقول متصل والطلب بيرمي SocketException
// (الطابور من داخل catch). أي `return` قبل أثر مرئي بيفشّل التست.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _MemoryStore implements OutboxStore {
  String? raw;
  @override
  Future<String?> read() async => raw;
  @override
  Future<void> write(String data) async => raw = data;
  @override
  Future<void> clear() async => raw = null;
  @override
  Future<void> quarantine() async => raw = null;
}

/// ريبو الشبكة عنده مقطوعة: كل إرسال بيرمي SocketException زي السوكت الحقيقي.
class _OfflineRepository extends FakeRepository {
  _OfflineRepository({
    required super.me,
    required super.chats,
    required super.messages,
  });

  @override
  Future<ChatMessage?> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    String? clientMsgId,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  }) async {
    calls.add('sendMessage:$text');
    throw const SocketException('offline');
  }
}

/// زي [_OfflineRepository] بس الشبكة بتقع بعد ٢٠٠ms: الطلب بيدخل وبعدين
/// بيرمي — أقرب لحالة السوكت اللي بيقطع في نص الطلب.
class _SlowOfflineRepository extends FakeRepository {
  _SlowOfflineRepository({
    required super.me,
    required super.chats,
    required super.messages,
  });

  @override
  Future<ChatMessage?> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    String? clientMsgId,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  }) async {
    calls.add('sendMessage:$text');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    throw const SocketException('offline');
  }
}

/// السيرفر بيرد من غير صف (رد مش 2xx اتلغى في الطريق): الإرسال "نجح"
/// في نظر الـawait بس مفيش رسالة اتخزنت.
class _NullRepository extends FakeRepository {
  _NullRepository({
    required super.me,
    required super.chats,
    required super.messages,
  });

  @override
  Future<ChatMessage?> sendMessage({
    required String chatId,
    required String senderId,
    required String text,
    String? clientMsgId,
    String type = 'text',
    Map<String, dynamic>? metadata,
    String? replyTo,
  }) async {
    calls.add('sendMessage:$text');
    return null;
  }
}

const AppUser _me = AppUser(
  id: 'u1',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

const String _text = 'رسالة والشبكة مقطوعة';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MemoryStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = _MemoryStore();
    // الربط بحساب في `setUp` (زون حقيقي): نداء `path_provider` جوه زون
    // الاختبار بيفضل معلّق للأبد.
    await Outbox.instance.useUser('u1');
    addTearDown(() => NetworkStatus.instance.debugSetOnline(true));
  });

  /// مكان التخزين جوه جسم الاختبار: أقفال الطابور بتتبني في الزون اللي
  /// بتتنادى فيه، ولو اتبنت في `setUp` (زون حقيقي) الـawait بتاعها مش
  /// بيتصفّى في زون الاختبار فيفضل الحفظ معلّق.
  void bindStore() => Outbox.instance.useStoreForTest(store);

  Future<void> open(WidgetTester tester, FakeRepository repo) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: directChat(),
    )));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
  }

  Future<void> typeAndSend(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField).last, _text);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).last);
    await tester.pumpAndSettle();
  }

  /// نفس التوقعات للمسارين: فقاعة + مستنية + محفوظة على الجهاز.
  Future<void> expectNothingDropped() async {
    expect(find.text(_text), findsWidgets,
        reason: 'الرسالة لازم تبان في الشات، مش تختفي');
    final List<OutboxItem> pending = await Outbox.instance.forChat('chat-1');
    expect(pending.map((OutboxItem e) => e.text), contains(_text),
        reason: 'الرسالة لازم تكون في الطابور عشان تتبعت لوحدها');
    expect(pending.single.failed, isFalse,
        reason: 'أوفلاين = مستنية النت، مش فشل يحتاج تدخّل');
    expect(store.raw ?? '', contains(_text),
        reason: 'الحفظ لازم يوصل التخزين، مش الذاكرة بس');
  }

  testWidgets('العلم أوفلاين: فقاعة + حالة مستنية + النص محفوظ على الجهاز',
      (WidgetTester tester) async {
    bindStore();
    final FakeRepository repo = _OfflineRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await open(tester, repo);
    // الشبكة بتتقطع بعد ما الشات فتح (الفحص الخفيف بيرجّع «متصل» عند الفتح).
    NetworkStatus.instance.debugSetOnline(false);
    expect(NetworkStatus.instance.isOnline, isFalse);
    await typeAndSend(tester);

    await expectNothingDropped();
    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')),
      isEmpty,
      reason: 'أوفلاين معروف: مفيش محاولة شبكة أصلًا',
    );
  });

  testWidgets('العلم متصل والطلب بيرمي SocketException: نفس الأثر',
      (WidgetTester tester) async {
    bindStore();
    final FakeRepository repo = _OfflineRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await open(tester, repo);
    NetworkStatus.instance.debugSetOnline(true);
    await typeAndSend(tester);

    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')),
      isNotEmpty,
      reason: 'جرّب يبعت فعلًا وبعدين عرف إن الشبكة مقطوعة',
    );
    await expectNothingDropped();
  });

  testWidgets('متصل والطلب بيرمي بعد ٢٠٠ms: الفقاعة عايشة بعد ٥ ثواني',
      (WidgetTester tester) async {
    bindStore();
    final FakeRepository repo = _SlowOfflineRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await open(tester, repo);
    NetworkStatus.instance.debugSetOnline(true);
    await tester.enterText(find.byType(TextField).last, _text);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).last);
    // أول فريم بعد الضغط: الفقاعة والمسح.
    await tester.pump();
    expect(find.text(_text), findsWidgets, reason: 'الفقاعة بتبان على طول');

    // الطلب بيرمي أوفلاين بعد ٢٠٠ms.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    // النص مش في صندوق الكتابة، فالمطابقة دي لازم تكون فقاعة.
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      isEmpty,
      reason: 'الصندوق اتفضى مع الإدراج، فالنص مش هيرجع فيه',
    );
    expect(find.text(_text), findsWidgets,
        reason: 'الفقاعة لسه موجودة بعد فشل الطلب');

    // وبعد ٥ ثواني كمان — مش لحظة وخلاص.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(_text), findsWidgets,
        reason: 'الفقاعة عايشة بعد ٥ ثواني، مش اختفت مع إعادة الرسم');
    final List<OutboxItem> pending = await Outbox.instance.forChat('chat-1');
    expect(pending.map((OutboxItem e) => e.text), contains(_text),
        reason: 'وفي الطابور صف للرسالة دي');
    expect(store.raw ?? '', contains(_text),
        reason: 'والصف محفوظ على الجهاز');
  });

  testWidgets('المسار السعيد: الإرسال بيرجّع صف — مفيش صف في الطابور',
      (WidgetTester tester) async {
    bindStore();
    // ريبو بيرجّع الصف زي السيرفر بالظبط (مش null).
    final FakeRepository repo = FakeRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await open(tester, repo);
    NetworkStatus.instance.debugSetOnline(true);
    await typeAndSend(tester);

    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')),
      isNotEmpty,
      reason: 'محاولة إرسال واحدة',
    );
    expect(find.text(_text), findsWidgets, reason: 'الرسالة ظاهرة في الشات');
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing,
        reason: 'مفيش علامة فشل على رسالة نجحت');
    expect(await Outbox.instance.forChat('chat-1'), isEmpty,
        reason: 'النجاح ما بيدخلش الطابور — مفيش إعادة إرسال ولا تكرار');
  });

  testWidgets('رد من غير صف (null) مش معناه إن الرسالة اتبعتت', (WidgetTester tester) async {
    bindStore();
    final FakeRepository repo = _NullRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await open(tester, repo);
    NetworkStatus.instance.debugSetOnline(true);
    await typeAndSend(tester);

    expect(
      repo.calls.where((String c) => c.startsWith('sendMessage:')),
      isNotEmpty,
      reason: 'محاولة الإرسال حصلت',
    );
    // الفقاعة ما تختفيش، والصف يروح الطابور.
    expect(find.text(_text), findsWidgets,
        reason: 'الفقاعة بتفضل — الرسالة مش اتبعتت');
    final List<OutboxItem> pending = await Outbox.instance.forChat('chat-1');
    expect(pending.map((OutboxItem e) => e.text), contains(_text),
        reason: 'رد من غير صف = رسالة مستحقة، مش نجاح');
  });

  testWidgets('رجوع الشبكة: الرسالة المستنية بتتبعت لوحدها',
      (WidgetTester tester) async {
    bindStore();
    final FakeRepository offline = _OfflineRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    await open(tester, offline);
    NetworkStatus.instance.debugSetOnline(false);
    await typeAndSend(tester);
    expect(await Outbox.instance.forChat('chat-1'), hasLength(1));

    // الشبكة رجعت: التصريف بيعيد المحاولة بنفس العنصر.
    final FakeRepository online = FakeRepository(
      me: _me,
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );
    NetworkStatus.instance.debugSetOnline(true);
    await OutboxFlusher.flush(repository: online, uid: 'u1');
    await tester.pumpAndSettle();

    expect(await Outbox.instance.forChat('chat-1'), isEmpty,
        reason: 'الطابور اتصرف بعد رجوع الشبكة');
    expect(
      online.calls.where((String c) => c.startsWith('sendMessage:$_text')),
      isNotEmpty,
      reason: 'الرسالة وصلت السيرفر من غير ما المستخدم يعمل حاجة',
    );
  });
}
