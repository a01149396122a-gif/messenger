// أداة تدقيق: كل عنصر قابل للمس في شاشة الشات والقوائم اللي بتفتح منها.
//
// مش اختبار بيفشل — أداة بتطبع سطر لكل عنصر:
//   A3|<case>|<item>|<token>|<detail>
// token = EFFECT / NO-EFFECT / THROW / ABSENT
//
// بيتشغل بـ: flutter test test/audit/chat_surface_audit_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

class _Obs extends NavigatorObserver {
  int pushes = 0;
  int pops = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) => pushes++;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previous) => pops++;
}

String _snapshot(WidgetTester tester, FakeRepository repo, _Obs obs) {
  final texts = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    final d = w.data;
    if (d != null && d.trim().isNotEmpty) texts.add(d.trim());
  }
  texts.sort();
  final overlays = find
      .byWidgetPredicate((w) =>
          w is Dialog ||
          w is SnackBar ||
          w is PopupMenuItem<dynamic> ||
          w.runtimeType.toString().contains('BottomSheet'))
      .evaluate()
      .length;
  return '${obs.pushes}|$overlays|${repo.calls.length}|${texts.join('~')}';
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

ChatMessage _m({
  String id = 'm1',
  int seq = 1,
  String senderId = 'me',
  String content = 'النص',
  String type = 'text',
  DateTime? createdAt,
  DateTime? deletedAt,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: senderId,
      content: content,
      type: type,
      createdAt: createdAt ?? DateTime.now().subtract(const Duration(minutes: 2)),
      deletedAt: deletedAt,
    );

/// بيفتح الشات على رسالة واحدة ويرجّع الريبو.
Future<FakeRepository> _open(
  WidgetTester tester, {
  required ChatMessage message,
  ChatSummary? chat,
  Map<String, String>? extra,
}) async {
  final ChatSummary c = chat ?? directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[c],
    messages: <String, List<ChatMessage>>{
      c.id: <ChatMessage>[message],
    },
  );
  await tester.pumpWidget(_app(repo, c));
  await _settle(tester);
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _openMenu(WidgetTester tester, String text) async {
  await tester.longPress(find.textContaining(text).first);
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// بيسكرول قائمة الرسالة لحد ما البند يبان. القائمة بيتسحب جواها.
Future<bool> _revealItem(WidgetTester tester, String label) async {
  final Finder target = find.text(label);
  if (target.evaluate().isEmpty) return false;
  final Finder menuScroll = find.descendant(
    of: find.byWidgetPredicate(
        (w) => w is SingleChildScrollView && w.padding != null),
    matching: find.byType(Scrollable),
  );
  try {
    await tester.ensureVisible(target.last);
    await _settle(tester);
    return true;
  } catch (_) {
    if (menuScroll.evaluate().isEmpty) return true;
    await tester.scrollUntilVisible(target.last, 60,
        scrollable: menuScroll.first);
    await _settle(tester);
    return true;
  }
}

List<String> _menuItems(WidgetTester tester) {
  final out = <String>[];
  for (final e in find.byType(ListTile).evaluate()) {
    final tile = e.widget as ListTile;
    final title = tile.title;
    if (title is Text && (title.data ?? '').isNotEmpty) out.add(title.data!);
  }
  return out;
}

/// بيدوس عنصر في القائمة اللي فاتحة، ويطبع الأثر.
Future<void> _press(
  WidgetTester tester,
  String caseName,
  String label, {
  bool present = true,
}) async {
  if (!present) {
    // ignore: avoid_print
    print('A3|$caseName|$label|ABSENT|مش موجود في القائمة');
    return;
  }
  final repo = _lastRepo!;
  final obs = _lastObs!;
  final before = _snapshot(tester, repo, obs);
  final callsBefore = repo.calls.length;
  String detail = '';
  Object? thrown;
  try {
    await _revealItem(tester, label);
    await tester.tap(find.text(label).last, warnIfMissed: false);
    await _settle(tester);
  } catch (e) {
    thrown = e;
  }
  final late = tester.takeException();
  final after = _snapshot(tester, repo, obs);
  final newCalls = repo.calls.sublist(
      callsBefore.clamp(0, repo.calls.length), repo.calls.length);
  if (thrown != null || late != null) {
    detail = 'exc:${(thrown ?? late).runtimeType}';
    // ignore: avoid_print
    print('A3|$caseName|$label|THROW|$detail');
    return;
  }
  if (newCalls.isNotEmpty) detail = 'calls:${newCalls.join(',')}';
  final changed = before != after;
  if (changed && detail.isEmpty) {
    detail = _diff(before, after);
  }
  // ignore: avoid_print
  print('A3|$caseName|$label|${changed || newCalls.isNotEmpty ? 'EFFECT' : 'NO-EFFECT'}|$detail');
}

String _diff(String before, String after) {
  final b = before.split('|');
  final a = after.split('|');
  final parts = <String>[];
  if (b[0] != a[0]) parts.add('nav:${b[0]}->${a[0]}');
  if (b[1] != a[1]) parts.add('overlay:${b[1]}->${a[1]}');
  if (b.length > 3 && a.length > 3 && b[3] != a[3]) parts.add('text-changed');
  return parts.isEmpty ? 'state-changed' : parts.join(',');
}

FakeRepository? _lastRepo;
_Obs? _lastObs;

/// بيفتح القائمة ويطبع بنودها، وبعدين يدوس كل بند على نسخة جديدة من الشاشة.
Future<void> _auditMenu(
  WidgetTester tester,
  String caseName, {
  required ChatMessage message,
  ChatSummary? chat,
  required List<String> expect,
  required String anchor,
}) async {
  // 1) البنود اللي بتظهر فعلًا.
  var repo = await _open(tester, message: message, chat: chat);
  await _openMenu(tester, anchor);
  final items = _menuItems(tester);
  // ignore: avoid_print
  print('A3|$caseName|(البنود)|LIST|${items.join(' / ')}');
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();

  // 2) كل بند لوحده على نسخة نظيفة.
  for (final label in expect) {
    repo = await _open(tester, message: message, chat: chat);
    final obs = _Obs();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        navigatorObservers: <NavigatorObserver>[obs],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatScreen(
            repository: repo,
            me: repo.me,
            chat: chat ?? directChat()),
      ),
    );
    await _settle(tester);
    await tester.pumpAndSettle();
    _lastRepo = repo;
    _lastObs = obs;
    await _openMenu(tester, anchor);
    final present = find.text(label).evaluate().isNotEmpty;
    await _press(tester, caseName, label, present: present);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _lastRepo = null;
    _lastObs = null;
  });

  const items = <String>[
    'تحديد رسايل',
    'رد على الرسالة',
    'ثبّت الرسالة',
    'انسخ النص',
    'مشاركة',
    'احفظ الرسالة',
    'تحويل',
    'تعديل',
    'حذف',
  ];

  testWidgets('قائمة رسالتي النصية', (tester) async {
    await _auditMenu(
      tester,
      'menu-mine-text',
      message: _m(content: 'رسالتي'),
      anchor: 'رسالتي',
      expect: items,
    );
  });

  testWidgets('قائمة رسالة الطرف التاني', (tester) async {
    await _auditMenu(
      tester,
      'menu-theirs-text',
      message: _m(content: 'رسالة سارة', senderId: 'friend'),
      anchor: 'رسالة سارة',
      expect: items,
    );
  });

  testWidgets('قائمة رسالة قديمة (ساعتين)', (tester) async {
    await _auditMenu(
      tester,
      'menu-old-text',
      message: _m(
        content: 'قديمة',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      anchor: 'قديمة',
      expect: items,
    );
  });

  testWidgets('قائمة رسالة صورة', (tester) async {
    await _auditMenu(
      tester,
      'menu-image',
      message: _m(content: 'photo-1.png', type: 'image'),
      anchor: 'photo-1.png',
      expect: items,
    );
  });

  testWidgets('قائمة رسالة محذوفة', (tester) async {
    await _auditMenu(
      tester,
      'menu-deleted',
      message: _m(
        content: ' ',
        deletedAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
      anchor: 'رسالة محذوفة',
      expect: items,
    );
  });

  testWidgets('قائمة رسالة نظام', (tester) async {
    final repo = await _open(
      tester,
      message: _m(content: 'ضاف سارة', type: 'system'),
    );
    _lastRepo = repo;
    _lastObs = _Obs();
    await _openMenu(tester, 'ضاف سارة');
    final items = _menuItems(tester);
    // ignore: avoid_print
    print('A3|menu-system|(البنود)|LIST|${items.join(' / ')}');
  });

  testWidgets('قائمة رسالة حد تاني وأنا أدمن في جروب', (tester) async {
    await _auditMenu(
      tester,
      'menu-group-admin',
      message: _m(content: 'كلام سارة', senderId: 'friend'),
      chat: groupChat(),
      anchor: 'كلام سارة',
      expect: items,
    );
  });
}
