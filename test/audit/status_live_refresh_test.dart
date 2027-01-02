// سبب الملف: تاب «التحديثات» كان بيقرا الفيد مرة واحدة عند الفتح، فالحالة
// الجديدة اللي بتنشر بعد كده مكانت بتظهر إلا لو المستخدم سحب لتحت أو غيّر
// التبويب. المستخدم بيفتح التاب ويفضل شايف قايمة قديمة. المطلوب: قراءة
// دورية ساكتة تخلي الصف الجديد يظهر من غير أي تصرف من المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/theme/app_theme.dart';

import '../fake_status_repository.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 22, 18);
  const AppUser me = AppUser(id: 'me', username: 'me', displayName: 'أنا');

  StatusFeed feedOf(List<StatusAuthor> authors) {
    final List<StatusItem> items = <StatusItem>[];
    final Map<String, StatusAuthor> map = <String, StatusAuthor>{};
    for (final StatusAuthor author in authors) {
      map[author.id] = author;
      items.add(fakeTextStatus(
        id: 's-${author.id}',
        userId: author.id,
        text: 'حالة ${author.displayName}',
        createdAt: now.subtract(const Duration(minutes: 5)),
      ));
    }
    return StatusFeed(items: items, authors: map, mySeenIds: <String>{});
  }

  testWidgets('حالة جديدة بتظهر من غير سحب ولا تغيير تبويب', (tester) async {
    final FakeStatusRepository repo = FakeStatusRepository(
      feed: feedOf(<StatusAuthor>[fakeAuthor('a', 'أحمد')]),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: StatusPage(
          repository: repo,
          me: me,
          now: () => now,
          pollInterval: const Duration(seconds: 5),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('أحمد'), findsOneWidget, reason: 'الصف الأول لازم يبان');
    expect(find.text('منى'), findsNothing);

    // حالة جديدة اتنشرت على السيرفر بعد ما الشاشة فتحت.
    repo.setFeed(feedOf(<StatusAuthor>[
      fakeAuthor('a', 'أحمد'),
      fakeAuthor('b', 'منى'),
    ]));

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('منى'), findsOneWidget,
        reason: 'القراءة الدورية لازم تجيب الصف الجديد من غير تصرف من المستخدم');
  });

  testWidgets('القراءة بتقف بعد خمول من غير لمس', (tester) async {
    final FakeStatusRepository repo = FakeStatusRepository(
      feed: feedOf(<StatusAuthor>[fakeAuthor('a', 'أحمد')]),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: StatusPage(
          repository: repo,
          me: me,
          now: () => now,
          pollInterval: const Duration(seconds: 5),
          idleTimeout: const Duration(seconds: 15),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // ٣ قراءات (٥ث × ٣ = ١٥ث) وبعدها المؤقّت بيقف.
    await tester.pump(const Duration(seconds: 60));
    final int afterIdle = repo.loadCalls;
    await tester.pump(const Duration(seconds: 60));
    expect(repo.loadCalls, afterIdle,
        reason: 'بعد الخمول مفيش طلبات جديدة — ده اللي بيوفر النت');

    // لمسة واحدة بترجّع القراءة.
    await tester.tapAt(const Offset(200, 400));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 200));
    expect(repo.loadCalls, greaterThan(afterIdle),
        reason: 'أول لمسة بترجّع القراءة الدورية');
  });

  testWidgets('مفيش قراءة دورية وانت بره التطبيق', (tester) async {
    final FakeStatusRepository repo = FakeStatusRepository(
      feed: feedOf(<StatusAuthor>[fakeAuthor('a', 'أحمد')]),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: StatusPage(
          repository: repo,
          me: me,
          now: () => now,
          pollInterval: const Duration(seconds: 5),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final int before = repo.loadCalls;

    // الدورة الكاملة: resumed → inactive → hidden → paused (والرجوع بالعكس)
    // — أي قفز بيرمي «Invalid state transition» من AppLifecycleListener.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 30));
    expect(repo.loadCalls, before,
        reason: 'بره التطبيق مفيش قراءات — نت وبطارية على الفاضي');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // مش pumpAndSettle: المؤقّت الدوري بيسيب فريمات مجدولة على طول.

    expect(repo.loadCalls, greaterThan(before),
        reason: 'الرجوع للتطبيق بيقرا مرة على طول');
  });
}
