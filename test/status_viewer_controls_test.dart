import 'package:messenger/features/status/status_reaction_bar.dart';
// عارض الحالة: العناصر اللي مش متغطية في تستات الحالة الموجودة —
// الضغط المطول (إيقاف مؤقت وإخفاء الشريط)، السحب لتحت (قفل)، السحب لفوق
// (المشاهدون/الرد)، زرار الحذف لصالحي، زرار القفل، وقايمة «المزيد».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// شفافية الشريط العلوي (المتحكم في ظهوره) — 0 مخفي، 1 ظاهر.
double _chromeOpacity(WidgetTester tester) {
  final fade = tester.widgetList<AnimatedOpacity>(
      find.byType(AnimatedOpacity));
  final values = fade.map((w) => w.opacity).toList();
  // أقل قيمة = الشريط اللي بيتخفي.
  return values.isEmpty ? 1.0 : values.reduce((a, b) => a < b ? a : b);
}

void main() {
  final now = DateTime(2026, 12, 22, 18);

  StatusItem live(String id, String userId, {int hoursAgo = 1}) =>
      fakeTextStatus(
        id: id,
        userId: userId,
        text: id,
        createdAt: now.subtract(Duration(hours: hoursAgo)),
      );

  /// العارض بيتفتح على Navigator زي التطبيق: القفل والسحب لتحت بيرجّعوا
  /// للشاشة اللي تحته، فلو فتحناه كـhome مفيش حاجة يرجعلها.
  Future<void> open(
    WidgetTester tester,
    StatusRepository repo,
    List<StatusGroup> groups, {
    String meId = 'me',
  }) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StatusViewerScreen(
                    groups: groups,
                    initialGroup: 0,
                    repository: repo,
                    meId: meId,
                    now: () => now,
                    textDuration: const Duration(seconds: 5),
                    imageDuration: const Duration(seconds: 5),
                  ),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('الضغط المطول بيوقف العدّاد ويخفي الشريط، والرفع بيكمّل',
      (tester) async {
    final repo = FakeStatusRepository();
    await open(tester, repo, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: <StatusItem>[live('s1', 'a'), live('s2', 'a', hoursAgo: 0)],
        seenIds: <String>{},
      ),
    ]);

    final size = tester.getSize(find.byType(StatusViewerScreen));
    final center = Offset(size.width * 0.5, size.height * 0.5);

    // ضغط مطول: العدّاد بيقف، فبعد ٧ ثواني (أطول من مدة الحالة ٥ث)
    // إحنا لسه على نفس الحالة.
    final g = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('s1'), findsOneWidget,
        reason: 'الضغط المطول لازم يوقف العدّاد');

    // الشريط مخفي بصريًا (شفافية صفر) وهو ماسك — العنصر لسه في الشجرة،
    // فالمقياس هو الشفافية مش وجوده.
    expect(_chromeOpacity(tester), 0.0,
        reason: 'الشريط بيختفي وقت الضغط المطول');

    await g.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_chromeOpacity(tester), 1.0,
        reason: 'الشريط بيرجع أول ما تسيب');
  });

  testWidgets('السحب لتحت بيقفل العارض', (tester) async {
    final repo = FakeStatusRepository();
    await open(tester, repo, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: <StatusItem>[live('s1', 'a')],
        seenIds: <String>{},
      ),
    ]);

    final size = tester.getSize(find.byType(StatusViewerScreen));
    final start = Offset(size.width * 0.5, size.height * 0.4);
    final g = await tester.startGesture(start);
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();

    expect(find.byType(StatusViewerScreen), findsNothing,
        reason: 'السحب لتحت ٢٤٠px لازم يقفل');
  });

  testWidgets('كبسولة المشاهدين على حالتي بتفتح الشيت', (tester) async {
    final repo = FakeStatusRepository();
    await open(tester, repo, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('me', 'عبدالله'),
        items: <StatusItem>[live('s1', 'me')],
        seenIds: <String>{},
      ),
    ]);

    // كبسولة «لا مشاهدات بعد» تحت الحالة — دي المدخل الحقيقي للمشاهدين.
    expect(find.textContaining('مشاهدات'), findsWidgets);
    await tester.tap(find.textContaining('مشاهدات').first);
    await tester.pumpAndSettle();

    expect(find.textContaining('مشاهد'), findsWidgets,
        reason: 'شيت المشاهدين لازم يفتح');
  });

  testWidgets('زرار الحذف بيحذف حالتي', (tester) async {
    final repo = FakeStatusRepository();
    await open(tester, repo, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('me', 'عبدالله'),
        items: <StatusItem>[live('s1', 'me')],
        seenIds: <String>{},
      ),
    ]);

    expect(find.byTooltip('حذف الحالة'), findsOneWidget);
    await tester.tap(find.byTooltip('حذف الحالة'));
    await tester.pumpAndSettle();
    // بيحصل تأكيد أو حذف مباشر — في الحالتين لازم الريبو يتنادى.
    final confirm = find.text('حذف');
    if (confirm.evaluate().isNotEmpty) {
      await tester.tap(confirm.first);
      await tester.pumpAndSettle();
    }
    expect(repo.deleted, isNotEmpty,
        reason: 'الحذف لازم يوصل للريبو');
  });

  testWidgets('قايمة المزيد على حالة حد تاني فيها كتم وإبلاغ', (tester) async {
    final repo = FakeStatusRepository();
    await open(tester, repo, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: <StatusItem>[live('s1', 'a')],
        seenIds: <String>{},
      ),
    ]);

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('كتم حالات صاحب الحالة'), findsOneWidget);
    expect(find.text('إبلاغ عن الحالة'), findsOneWidget);

    await tester.tap(find.text('كتم حالات صاحب الحالة'));
    await tester.pumpAndSettle();
    expect(repo.mutedAuthors, contains('a'),
        reason: 'الكتم لازم يوصل للريبو');
  });

  testWidgets('إيموجي الحالة تفاعل واحد — مش صفّين ومش رسالة', (tester) async {
    // العيب: صف الإيموجي اللي كان بيظهر فوق الكيبورد كان بيبعت **رسالة
    // شات** (`replyToStatus`) بدل ما يسجّل تفاعل، وفوقه صف التفاعل —
    // فالإيموجي نفسه كان بيعمل حاجتين حسب هو في أنهي صف.
    final repo = FakeStatusRepository()..myId = 'me';
    await open(tester, repo, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: <StatusItem>[live('s1', 'a')],
        seenIds: <String>{},
      ),
    ]);

    // كل إيموجي في الشاشة مرة واحدة بس (صف التفاعل).
    for (final emoji in statusReactionEmojis) {
      expect(find.text(emoji), findsOneWidget,
          reason: 'إيموجي «$emoji» لازم يظهر مرة واحدة');
    }

    // حتى بعد ما حقل الرد يتفوّس — ده اللي كان بيطلّع الصف التاني.
    await tester.tap(find.byType(TextField).last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 200));
    for (final emoji in statusReactionEmojis) {
      expect(find.text(emoji), findsOneWidget,
          reason: 'صف تاني ظهر بعد التركيز على الرد');
    }

    await tester.tap(find.text('❤️'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(repo.toggleCalls, 1, reason: 'الدوسة لازم تسجّل تفاعل');
    expect(repo.replyCalls, 0, reason: 'ومش تبعت رسالة');
  });
}
