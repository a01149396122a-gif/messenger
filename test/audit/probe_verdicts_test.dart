// تحقيقات مركّزة للحالات اللي المشّاية سابتها غامضة: عناصر «مختارة
// بالفعل» بنتأكد إنها بترجع للحالة الأصلية لما نغيّرها الأول، وألوان
// الحالة بنتأكد إن الاختيار بيتحرك، وصفوف اتغطّت بالهيدر بعد التمرير.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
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

import 'package:messenger/features/chat/chat_screen.dart';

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

  late SemanticsHandle semantics;
  setUp(() => semantics = TestWidgetsFlutterBinding.ensureInitialized()
      .ensureSemantics());
  tearDown(() => semantics.dispose());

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
    // الصف مش أول حاجة في الشاشة، والقايمة lazy: على ٨٠٠×٦٠٠ بيتحمل
    // الظاهر بس. البروب لازم يمرّر قبل ما يحكم إن الصف مش موجود — من غير
    // السكرول ده كان بيقول «مفيش» والصف موجود تحت.
    var rowVisible = row.evaluate().isNotEmpty;
    if (!rowVisible) {
      try {
        await tester.scrollUntilVisible(row, 200,
            scrollable: find.byType(Scrollable).first, maxScrolls: 20);
      } catch (_) {
        // لسه مش موجود: ده اللي البروب هيعرضه تحت.
      }
      await _settle(tester);
      rowVisible = row.evaluate().isNotEmpty;
    }
    final before = obs.pushes;
    await tester.tap(row, warnIfMissed: false);
    await _settle(tester);
    // ignore: avoid_print
    print('PROBE|devices|pushes=$before->${obs.pushes}'
        '|rowVisible=$rowVisible');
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

  // ============ الشات الجديد: البحث والتحديد والتلميح ============

  Future<void> pumpChat(WidgetTester t, FakeRepository r) async {
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl, child: child!),
      home: ChatScreen(repository: r, me: r.me, chat: directChat()),
    ));
    await _settle(t);
  }

  /// بيفتح شريط أكشن الرسالة بالضغط المطوّل على أول فقاعة.
  Future<bool> openMessageBar(WidgetTester t) async {
    final bubble = find.text('رسالة');
    if (bubble.evaluate().isEmpty) return false;
    await t.longPress(bubble.first, warnIfMissed: false);
    await _settle(t);
    return find.bySemanticsLabel('المزيد').evaluate().isNotEmpty ||
        find.byIcon(Icons.more_vert).evaluate().isNotEmpty;
  }

  /// ⋮ بتاع شريط الأكشن (مش ⋮ بتاع الهيدر).
  Future<void> tapOverflow(WidgetTester t) async {
    final overflow = find.bySemanticsLabel('المزيد');
    final target = overflow.evaluate().isNotEmpty
        ? overflow.first
        : find.byIcon(Icons.more_vert).last;
    await t.tap(target, warnIfMissed: false);
    await _settle(t);
  }

  testWidgets('probe: البحث بقى من ⋮ وبيفتح شريط البحث', (t) async {
    final r = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await pumpChat(t, r);
    final searchIconInHeader = find.byIcon(Icons.search).evaluate().length;
    final headerMenu = find.byTooltip('خيارات المحادثة');
    var menuHasSearch = false;
    var searchBarOpened = false;
    if (headerMenu.evaluate().isNotEmpty) {
      await t.tap(headerMenu.first, warnIfMissed: false);
      await _settle(t);
      menuHasSearch = find.text('بحث في المحادثة').evaluate().isNotEmpty;
      if (menuHasSearch) {
        await t.tap(find.text('بحث في المحادثة').last, warnIfMissed: false);
        await _settle(t);
        searchBarOpened = find.byType(TextField).evaluate().isNotEmpty;
        final shown = <String>[
          for (final e in find.byType(Text).evaluate())
            (e.widget as Text).data ?? ''
        ].where((s) => s.trim().isNotEmpty).take(10).join(' ~ ');
        // ignore: avoid_print
        print('PROBE|chat-search-after|texts=$shown'
            '|fields=${find.byType(TextField).evaluate().length}');
      }
    }
    // ignore: avoid_print
    print('PROBE|chat-search|'
        '${searchIconInHeader == 0 && menuHasSearch && searchBarOpened ? "PASS" : "FAIL"}'
        '|headerIcon=$searchIconInHeader|menu=$menuHasSearch|bar=$searchBarOpened');
  });

  testWidgets('probe: «تحديد رسايل» من ⋮ بيفتح وضع التحديد', (t) async {
    final r = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await pumpChat(t, r);
    final headerMenu = find.byTooltip('خيارات المحادثة');
    var inMenu = false;
    var selectionMode = false;
    if (headerMenu.evaluate().isNotEmpty) {
      await t.tap(headerMenu.first, warnIfMissed: false);
      await _settle(t);
      inMenu = find.text('تحديد رسايل').evaluate().isNotEmpty;
      if (inMenu) {
        await t.tap(find.text('تحديد رسايل').last, warnIfMissed: false);
        await _settle(t);
        // وضع التحديد: هيدر التحديد فيه «إلغاء التحديد» وعدّاد.
        selectionMode =
            find.bySemanticsLabel('إلغاء التحديد').evaluate().isNotEmpty ||
                find.text('اختر رسايل').evaluate().isNotEmpty ||
                find.textContaining('محدد').evaluate().isNotEmpty;
        final shown = <String>[
          for (final e in find.byType(Text).evaluate())
            (e.widget as Text).data ?? ''
        ].where((s) => s.trim().isNotEmpty).take(10).join(' ~ ');
        // ignore: avoid_print
        print('PROBE|chat-select-after|texts=$shown');
      }
    }
    // ignore: avoid_print
    print('PROBE|chat-select|${inMenu && selectionMode ? "PASS" : "FAIL"}'
        '|في-القائمة=$inMenu|الوضع=$selectionMode');
  });

  testWidgets('probe: تلميح التسجيل بيظهر مرة وبيتخزن', (t) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final r = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await pumpChat(t, r);
    final first = find.text('اضغط مع الاستمرار عشان تسجل').evaluate().isNotEmpty;
    final understand = find.text('فهمت');
    if (understand.evaluate().isNotEmpty) {
      await t.tap(understand.first, warnIfMissed: false);
      await _settle(t);
    }
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getBool('voice_hint_seen_v1');
    // إعادة فتح الشات بعد «فهمت»: التلميح ما يرجعش.
    final r2 = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await pumpChat(t, r2);
    final second = find.text('اضغط مع الاستمرار عشان تسجل').evaluate().isNotEmpty;
    // ignore: avoid_print
    print('PROBE|voice-hint|'
        '${first && stored == true && !second ? "PASS" : "FAIL"}'
        '|أول-فتح=$first|محفوظ=$stored|تاني-فتح=$second');
  });

  testWidgets('probe: شريحة الكاميرا بتسأل صورة ولا فيديو', (t) async {
    final r = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await pumpChat(t, r);
    // الشرائح مش ظاهرة غير لما شريحة المرفقات تتفتح.
    final before = find.text('كاميرا').evaluate().isNotEmpty;
    final attach = find.byIcon(Icons.attach_file_rounded);
    if (attach.evaluate().isNotEmpty) {
      await t.tap(attach.first, warnIfMissed: false);
      await _settle(t);
    }
    final chip = find.text('كاميرا');
    final present = chip.evaluate().isNotEmpty;
    var asked = false;
    if (present) {
      await t.tap(chip.first, warnIfMissed: false);
      await _settle(t);
      asked = find.text('صورة').evaluate().isNotEmpty &&
          find.text('فيديو').evaluate().isNotEmpty;
    }
    // ignore: avoid_print
    print('PROBE|chat-camera|${present && asked ? "PASS" : "FAIL"}'
        '|قبل-الفتح=$before|شريحة=$present|سأل=$asked');
  });
}
