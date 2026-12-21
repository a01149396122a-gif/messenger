import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 20, 18);
  const me = AppUser(id: 'me', username: 'me', displayName: 'أنا', onboarded: true);

  testWidgets('مصغّر حالتي النصية بيكتب أول كلمتين', (tester) async {
    final repository = FakeStatusRepository(
      feed: StatusFeed(
        items: <StatusItem>[
          fakeTextStatus(
            id: 'm1',
            userId: 'me',
            text: 'حالة تجريبية واحدة',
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

    // أول كلمتين بس جوه الدايرة.
    expect(find.text('حالة تجريبية'), findsOneWidget);
  });
}
