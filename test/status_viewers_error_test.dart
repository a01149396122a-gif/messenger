// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/status/status_viewers_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  testWidgets('فشل تحميل المشاهدين ما بيظهرش كـ«مفيش مشاهدات لسه»',
      (tester) async {
    final repo = FakeStatusRepository()..viewersError = Exception('offline');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: StatusViewersSheet(repository: repo, statusId: 's1'),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('مش قادر أجيب المشاهدين'), findsOneWidget);
    expect(find.text('مفيش مشاهدات لسه'), findsNothing);
  });
}
