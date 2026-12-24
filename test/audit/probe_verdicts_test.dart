// تحقيقات مركّزة للحالات اللي المشّاية سابتها غامضة: عناصر «مختارة
// بالفعل» بنتأكد إنها بترجع للحالة الأصلية لما نغيّرها الأول، وألوان
// الحالة بنتأكد إن الاختيار بيتحرك، وصفوف اتغطّت بالهيدر بعد التمرير.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/stickers/sticker_edit_screen.dart';
import 'package:messenger/features/chat/stickers/sticker_pack_picker_sheet.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

class _Obs extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) => pushes++;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 2));
  tester.takeException();
}

List<String> _texts(WidgetTester tester) {
  final out = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    if ((w.data ?? '').isNotEmpty) out.add(w.data!);
  }
  out.sort();
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
          url: 'https://audit.supabase.co', anonKey: 'audit-anon-key');
    } catch (_) {}
  });
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('probe: color swatch moves the check', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: StatusComposerScreen(repository: FakeStatusRepository()),
    ));
    await _settle(tester);
    String owner() {
      final out = <String>[];
      for (var i = 0; i < 8; i++) {
        final sw = find.byKey(ValueKey<String>('status-color-$i'));
        if (sw.evaluate().isEmpty) continue;
        final chk = find.descendant(
            of: sw, matching: find.byIcon(Icons.check_rounded));
        if (chk.evaluate().isNotEmpty) out.add('$i');
      }
      return out.join(',');
    }

    final before = owner();
    final target = find.byKey(const ValueKey<String>('status-color-5'));
    // ignore: avoid_print
    print('PROBE|color|before=$before|found=${target.evaluate().length}');
    await tester.tap(target, warnIfMissed: false);
    await _settle(tester);
    final after = owner();
    // ignore: avoid_print
    print('PROBE|color|after=$after');
    await tester.tap(target, warnIfMissed: false);
    await _settle(tester);
    // ignore: avoid_print
    print('PROBE|color|again=${owner()}');
  });

  testWidgets('probe: chat list chip returns', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
          repository: repo,
          auth: AuthService(),
          me: repo.me,
          statusRepository: FakeStatusRepository()),
    ));
    await _settle(tester);
    final base = _texts(tester);
    await tester.tap(find.text('غير مقروءة'), warnIfMissed: false);
    await _settle(tester);
    final other = _texts(tester);
    await tester.tap(find.text('الكل'), warnIfMissed: false);
    await _settle(tester);
    final back = _texts(tester);
    // ignore: avoid_print
    print('PROBE|chip|changedOnOther=${base.join("~") != other.join("~")}'
        '|returned=${back.join("~") == base.join("~")}');
  });

  testWidgets('probe: bottom nav returns', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
          repository: repo,
          auth: AuthService(),
          me: repo.me,
          statusRepository: FakeStatusRepository()),
    ));
    await _settle(tester);
    final base = _texts(tester);
    await tester.tap(find.text('التحديثات'), warnIfMissed: false);
    await _settle(tester);
    final other = _texts(tester);
    await tester.tap(find.text('الدردشات'), warnIfMissed: false);
    await _settle(tester);
    final back = _texts(tester);
    // ignore: avoid_print
    print('PROBE|nav|changedOnOther=${base.join("~") != other.join("~")}'
        '|returned=${back.join("~") == base.join("~")}');
  });

  testWidgets('probe: group info tab returns', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: GroupInfoScreen(repository: repo, chat: groupChat(), me: repo.me),
    ));
    await _settle(tester);
    final base = _texts(tester);
    await tester.tap(find.text('الوسائط').last, warnIfMissed: false);
    await _settle(tester);
    final other = _texts(tester);
    await tester.tap(find.text('الأعضاء').last, warnIfMissed: false);
    await _settle(tester);
    final back = _texts(tester);
    // ignore: avoid_print
    print('PROBE|tab|changedOnOther=${base.join("~") != other.join("~")}'
        '|returned=${back.join("~") == base.join("~")}');
  });

  testWidgets('probe: settings devices row opens when visible', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    final obs = _Obs();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      navigatorObservers: <NavigatorObserver>[obs],
      home: const Scaffold(body: Center(child: Text('AUDIT-ROOT'))),
    ));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(
            builder: (_) => SettingsScreen(
                repository: repo,
                auth: AuthService(),
                me: repo.me,
                onSignOut: () async {}),
          ),
        );
    await _settle(tester);
    final row = find.text('الأجهزة المرتبطة');
    final before = obs.pushes;
    await tester.tap(row, warnIfMissed: false);
    await _settle(tester);
    // ignore: avoid_print
    print('PROBE|devices|pushes=$before->${obs.pushes}'
        '|rowVisible=${row.evaluate().isNotEmpty}');
  });

  // ============ بندي شيت الملصق: الوجهة اللي بيفتحوها ============

  testWidgets('probe: شيت اختيار الحزمة بيوري الحزم وبيرجّع اللي تتختار', (t) async {
    const packs = <StickerPack>[
      StickerPack(id: 'p1', name: 'حزمة الشغل', ownerId: 'me'),
      StickerPack(id: 'p2', name: 'حزمة السفر', ownerId: 'me'),
    ];
    StickerPack? picked;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl, child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                picked = await showStickerPackTargetSheet(context,
                    packs: packs);
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('افتح'));
    await _settle(t);
    final shown = find.text('حزمة الشغل').evaluate().isNotEmpty &&
        find.text('حزمة السفر').evaluate().isNotEmpty;
    await t.tap(find.text('حزمة السفر').last, warnIfMissed: false);
    await _settle(t);
    // ignore: avoid_print
    print('PROBE|pack-target|${shown && picked?.id == 'p2' ? "PASS" : "FAIL"}'
        '|shown=$shown|picked=${picked?.id}');
  });

  testWidgets('probe: شاشة تعديل الملصق بتفتح بالإيموجي وترجّع الجديد', (t) async {
    const sticker = StickerItem(id: 's1', path: 'x/1.webp', emojis: '😀');
    String? result;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl, child: child!),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showStickerEditScreen(context, sticker: sticker);
              },
              child: const Text('عدّل'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('عدّل'));
    await _settle(t);
    final opened = find.byType(StickerEditScreen).evaluate().isNotEmpty;
    final field = find.byType(TextField);
    final prefilled = field.evaluate().isNotEmpty &&
        t.widget<TextField>(field.first).controller?.text == '😀';
    if (field.evaluate().isNotEmpty) {
      await t.enterText(field.first, '😀😀');
      await _settle(t);
    }
    final save = find.text('حفظ');
    if (save.evaluate().isNotEmpty) {
      await t.tap(save.last, warnIfMissed: false);
      await _settle(t);
    }
    // ignore: avoid_print
    print('PROBE|sticker-edit|${opened && prefilled ? "PASS" : "FAIL"}'
        '|opened=$opened|prefilled=$prefilled|result=$result');
  });
}
