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
/// IconButton / TextButton / FilledButton / InkWell / GestureDetector عنده onTap.
///
/// الاستثناء الوحيد: الأجزاء الداخلية لـSwitch (Material بيرسم جوه
/// المسار 60×40، لكن هدف اللمس الحقيقي بتاعه 48 عن طريق
/// MaterialTapTargetSize.padded).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<List<String>> audit(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(textDirection: TextDirection.rtl, child: home),
    ));
    await tester.pumpAndSettle();

    final small = <String>[];
    for (final type in <Type>[
      IconButton,
      TextButton,
      FilledButton,
      InkWell,
      GestureDetector,
    ]) {
      for (final element in find.byType(type).evaluate()) {
        final widget = element.widget;
        final tappable = switch (widget) {
          InkWell(:final onTap) => onTap != null,
          GestureDetector(:final onTap) => onTap != null,
          _ => true,
        };
        if (!tappable) continue;

        var insideSwitch = false;
        final chain = <String>[];
        element.visitAncestorElements((a) {
          final name = a.widget.runtimeType.toString();
          chain.add(name);
          if (a.widget is Switch || name.contains('MaterialSwitch')) {
            insideSwitch = true;
          }
          return chain.length < 16;
        });
        if (insideSwitch) continue;

        final box = element.renderObject;
        if (box is! RenderBox || !box.hasSize) continue;
        final size = box.size;
        if (size.width < 48 || size.height < 48) {
          small.add('$type ${size.width.toStringAsFixed(0)}x'
              '${size.height.toStringAsFixed(0)} <- ${chain.join(' < ')}');
        }
      }
    }
    return small;
  }

  testWidgets('قايمة المحادثات', (tester) async {
    final small = await audit(
      tester,
      ChatListScreen(
        repository: polishChatsRepo(),
        auth: AuthService(),
        me: polishMe,
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  testWidgets('شاشة المحادثة', (tester) async {
    final small = await audit(
      tester,
      ChatScreen(
        repository: polishChatRepo(),
        me: polishMe,
        chat: polishChatSummary(),
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  testWidgets('الإعدادات', (tester) async {
    final small = await audit(
      tester,
      SettingsScreen(
        repository: FakeRepository(me: polishMe),
        auth: AuthService(),
        me: polishMe,
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });

  testWidgets('حسابي', (tester) async {
    final small = await audit(
      tester,
      ProfileScreen(
        repository: FakeRepository(me: polishMe),
        auth: AuthService(),
        me: polishMe,
      ),
    );
    expect(small, isEmpty, reason: small.join('\n'));
  });
}
