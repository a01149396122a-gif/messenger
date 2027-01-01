// «حذف للجميع» فشل: العلامة على الصف نفسه، مش توست بيختفي.
//
// العيب اللي كان: التوست بيقول «استنى الشبكة ترجع» ويعيش ٦ ثواني هو وزرار
// «حاول تاني». بعد كده مفيش أي أثر إن الحذف فشل، ومفيش حاجة تحاول تاني غير
// إن المستخدم يفتح القائمة من الأول ويعيد العملية.
//
// المطلوب: علامة صغيرة على الرسالة نفسها تفضل لحد ما الحذف ينجح أو المستخدم
// يشيلها، والضغطة المطوّلة على الرسالة تعيد المحاولة على طول (idempotent).
//
// بيتشغل بـ: flutter test test/delete_everyone_failure_marker_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const String kMark = 'الحذف فشل — حاول تاني';

class _FlakyDeleteRepo extends FakeRepository {
  _FlakyDeleteRepo({super.chats, super.messages});

  /// null = النداء بينجح. أي قيمة = بيرميها (فشل شبكة/سيرفر).
  Object? error;
  final List<String> deletedIds = <String>[];

  @override
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('deleteMessage:$messageId');
    final Object? failure = error;
    if (failure != null) throw failure;
    deletedIds.add(messageId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> pumpSteps(WidgetTester tester, [int n = 30]) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> openChat(WidgetTester tester, FakeRepository repo) async {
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
    await pumpSteps(tester);
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// يفتح قائمة الرسالة من الضغطة المطوّلة ويختار «حذف للجميع».
  Future<void> deleteForEveryoneFromMenu(WidgetTester tester) async {
    await tester.longPress(find.text('هتتحذف').first);
    await pumpSteps(tester, 20);
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await pumpSteps(tester, 20);
    await tester.tap(find.byKey(const Key('delete_for_everyone')));
    await pumpSteps(tester);
  }

  /// التوست بيقعد في آخر الشاشة فوق الكومپوزر — والرسالة الوحيدة بتقعد في
  /// نفس المكان. بنستنى التوست يختفي قبل أي لمس على الرسالة، زي المستخدم
  /// اللي بيستنى ثانية.
  Future<void> waitToastAway(WidgetTester tester) async {
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  _FlakyDeleteRepo repoWithMessage() => _FlakyDeleteRepo(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(
              id: 'm1',
              chatId: 'chat-1',
              seq: 1,
              senderId: 'me',
              content: 'هتتحذف',
              createdAt: DateTime.now(),
            ),
          ],
        },
      );

  int deleteCalls(FakeRepository repo) =>
      repo.calls.where((String c) => c.startsWith('deleteMessage')).length;

  testWidgets('الفشل بيسيب علامة على الرسالة نفسها', (tester) async {
    final repo = repoWithMessage()..error = Exception('network down');
    await openChat(tester, repo);
    await deleteForEveryoneFromMenu(tester);

    expect(deleteCalls(repo), 1);
    expect(find.text('هتتحذف'), findsOneWidget,
        reason: 'الحذف فشل: الرسالة لازم تفضل زي ما هي');
    expect(find.text(kMark), findsOneWidget,
        reason: 'مفيش علامة على الصف — المستخدم مش هيعرف إن الحذف فشل');
  });

  testWidgets('العلامة بتفضل بعد ما التوست يختفي', (tester) async {
    final repo = repoWithMessage()..error = Exception('network down');
    await openChat(tester, repo);
    await deleteForEveryoneFromMenu(tester);
    expect(find.text(kMark), findsOneWidget);

    // التوست بيعيش ثواني؛ العلامة المفروض تعيش أكتر منه بكتير.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    expect(find.text(kMark), findsOneWidget,
        reason: 'العلامة اختفت مع التوست — ده نفس العيب بس بشكل تاني');
    expect(find.text('هتتحذف'), findsOneWidget);
  });

  testWidgets('الدوس على العلامة بعد الفشل بيعيد المحاولة', (tester) async {
    final repo = repoWithMessage()..error = Exception('network down');
    await openChat(tester, repo);
    await deleteForEveryoneFromMenu(tester);
    expect(deleteCalls(repo), 1);

    // لسه فاشل: نفس النداء تاني، والعلامة تفضل واحدة (مش بتتكرر).
    // المحاولة التانية من **الدوس على العلامة نفسها**
    // (`_deleteFailedMark` → `_retryDeleteForEveryone`)؛ الضغطة المطوّلة
    // على الرسالة بقت تفتح القائمة العادية زي أي رسالة.
    await waitToastAway(tester);
    await tester.tap(find.text(kMark));
    await pumpSteps(tester, 30);

    expect(deleteCalls(repo), 2,
        reason: 'الدوس على العلامة ما حاولش تاني — المستخدم لسه عالق');
    expect(find.text(kMark), findsOneWidget,
        reason: 'العلامة اتكررت أو اختفت بعد محاولة فاشلة تانية');
    expect(find.text('هتتحذف'), findsOneWidget);
  });

  testWidgets('لما الحذف ينجح العلامة بتتشال', (tester) async {
    final repo = repoWithMessage()..error = Exception('network down');
    await openChat(tester, repo);
    await deleteForEveryoneFromMenu(tester);
    expect(find.text(kMark), findsOneWidget);

    repo.error = null; // الشبكة رجعت
    await waitToastAway(tester);
    // المحاولة من العلامة نفسها (زي التست اللي فوق).
    await tester.tap(find.text(kMark));
    await pumpSteps(tester, 40);

    expect(repo.deletedIds, <String>['m1']);
    expect(find.text(kMark), findsNothing,
        reason: 'العلامة فضلت بعد نجاح الحذف');
    expect(find.text('تم حذف هذه الرسالة'), findsOneWidget);
  });

  testWidgets('المستخدم يقدر يشيل العلامة، والقائمة ترجع عادية',
      (tester) async {
    final repo = repoWithMessage()..error = Exception('network down');
    await openChat(tester, repo);
    await deleteForEveryoneFromMenu(tester);
    expect(find.text(kMark), findsOneWidget);

    await waitToastAway(tester);
    expect(find.text('حاول تاني'), findsNothing, reason: 'التوست لسه ظاهر');
    await tester.tap(find.byIcon(Icons.close).last);
    await pumpSteps(tester, 20);
    expect(find.text(kMark), findsNothing,
        reason: 'زر الشيل مش شغال');

    // بعد الشيل الضغطة المطوّلة بترجع تفتح القائمة العادية.
    //
    // قفل منع التكرار (`_actionsTooSoon`) بيقيس الوقت الحقيقي مش وقت
    // الاختبار، وpump مش بيحرّكه — فبنستنى نص ثانية حقيقية قبل الضغطة
    // التانية، زي مستخدم فعلي.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 600)),
    );
    await tester.longPress(find.text('هتتحذف').first);
    await pumpSteps(tester, 40);
    expect(find.byIcon(Icons.delete_sweep_outlined), findsOneWidget,
        reason: 'القائمة ما رجعتش بعد شيل العلامة');
    expect(deleteCalls(repo), 1, reason: 'الضغطة المطوّلة عملت حذف من غير طلب');
  });
}
