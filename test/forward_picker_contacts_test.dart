// عطل: شيت التحويل كان بيعرض المحادثات بس، فجهة الاتصال المفردة (اللي
// عنده رقم/اسم ولسه مفتحش محادثة) ماكانتش بتظهر خالص.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/chat/forward_picker.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _app(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

const AppUser _person = AppUser(
  id: 'u-1',
  username: 'mona',
  displayName: 'منى',
);

void main() {
  testWidgets('جهة الاتصال بتظهر في الشيت وبترجع كـuserId', (tester) async {
    ForwardSelection? result;
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () async {
            result = await showForwardPicker(
              context,
              chats: const <Never>[],
              contacts: const <AppUser>[_person],
              meId: 'me',
            );
          },
          child: const Text('تحويل'),
        ),
      ),
    )));

    await tester.tap(find.text('تحويل'));
    await tester.pumpAndSettle();

    expect(find.text('جهات اتصال'), findsOneWidget);
    expect(find.text('منى'), findsOneWidget);

    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('حوّل'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.userIds, <String>{'u-1'});
    expect(result!.chatIds, isEmpty);
  });

  testWidgets('من غير اختيار زرار التحويل معطّل', (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showForwardPicker(
            context,
            chats: const <Never>[],
            contacts: const <AppUser>[_person],
            meId: 'me',
          ),
          child: const Text('تحويل'),
        ),
      ),
    )));
    await tester.tap(find.text('تحويل'));
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
