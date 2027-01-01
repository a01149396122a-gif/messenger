// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/features/status/status_ring.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 20, 18);
  const me = AppUser(id: 'me', username: 'me', displayName: 'أنا', onboarded: true);
  const String statusText = 'حالة تجريبية واحدة';

  // التصميم الجديد: «حالتي» أفاتار كامل جوه حلقة، مش مصغّر نصي بكلمتين.
  // التأكيد القديم كان بيدوّر على 'حالة تجريبية' — نص مش موجود في الـfixture
  // أصلاً ('حالة تجريبية واحدة')، فكان مستحيل الفشل. هنا بنسأل عن النص
  // الحقيقي بالكامل، وبنثبت إن الأفاتار هو اللي جوه الحلقة.
  testWidgets('حالتي بقت أفاتار مش مصغّر نصي', (tester) async {
    final semantics = tester.ensureSemantics();
    final repository = FakeStatusRepository(
      feed: StatusFeed(
        items: <StatusItem>[
          fakeTextStatus(
            id: 'm1',
            userId: 'me',
            text: statusText,
            createdAt: now.subtract(const Duration(minutes: 5)),
          ),
        ],
        authors: <String, StatusAuthor>{'me': fakeAuthor('me', 'أنا')},
        mySeenIds: <String>{},
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(body: StatusTray(repository: repository, me: me, now: () => now)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // ١) نص الحالة الحقيقي مش بيترسم في الشريط خالص (لا جوه الدايرة ولا حوالينها).
    expect(find.text(statusText), findsNothing,
        reason: 'نص الحالة مايتكتبش في الشريط — الخانة أفاتار بس');

    // ٢) خانة «حالتي» نفسها موجودة، وقارئ الشاشة بيقراها «حالتي».
    final Finder mineTile = find.bySemanticsLabel('حالتي');
    expect(mineTile, findsWidgets,
        reason: 'خانة «حالتي» بتتقرا باسمها لقارئ الشاشة');

    // ٣) الأفاتار هو اللي بيترسم جوه حلقة «حالتي» — مش بس إن الحلقة موجودة.
    final Finder ringInMine = find.descendant(
      of: mineTile,
      matching: find.byType(StatusRing),
    );
    expect(ringInMine, findsOneWidget,
        reason: 'خانة «حالتي» لازم تكون حلقة حالة');
    expect(
      find.descendant(of: ringInMine, matching: find.byType(UserAvatar)),
      findsOneWidget,
      reason: 'جوه الحلقة أفاتار المستخدم',
    );

    semantics.dispose();
  });
}
