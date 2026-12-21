import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'polish_fixtures.dart';

/// تدقيق أهداف اللمس: كل عنصر بيتضغط لازم يبقى 48×48 على الأقل.
///
/// بيمشي على الشاشات الرئيسية وبيقيس صندوق الرسم الفعلي لكل
/// IconButton / TextButton / InkWell / GestureDetector عنده onTap.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> audit(WidgetTester tester, String screen, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(textDirection: TextDirection.rtl, child: home),
    ));
    await tester.pumpAndSettle();

    final small = <String>[];
    for (final type in <Type>[IconButton, TextButton, FilledButton, InkWell, GestureDetector]) {
      for (final element in find.byType(type).evaluate()) {
        final widget = element.widget;
        final tappable = switch (widget) {
          InkWell(:final onTap) => onTap != null,
          GestureDetector(:final onTap) => onTap != null,
          _ => true,
        };
        if (!tappable) continue;
        final box = element.renderObject;
        if (box is! RenderBox || !box.hasSize) continue;
        final size = box.size;
        if (size.width < 48 || size.height < 48) {
          final chain = <String>[];
          element.visitAncestorElements((a) {
            final n = a.widget.runtimeType.toString();
            if (!n.startsWith('_')) chain.add(n);
            return chain.length < 6;
          });
          small.add('$type ${size.width.toStringAsFixed(0)}x${size.height.toStringAsFixed(0)} <- ${chain.join(' < ')}');
        }
      }
    }
    // ignore: avoid_print
    print('[$screen] أهداف أقل من 48: ${small.length}');
    for (final s in small) {
      // ignore: avoid_print
      print('  - $s');
    }
  }

  testWidgets('audit', (tester) async {
    await audit(tester, 'chats', ChatListScreen(repository: polishChatsRepo(), auth: AuthService(), me: polishMe));
    await audit(tester, 'chat', ChatScreen(repository: polishChatRepo(), me: polishMe, chat: polishChatSummary()));
    await audit(tester, 'settings', SettingsScreen(repository: FakeRepository(me: polishMe), auth: AuthService(), me: polishMe));
    await audit(tester, 'profile', ProfileScreen(repository: FakeRepository(me: polishMe), auth: AuthService(), me: polishMe));
  });
}
