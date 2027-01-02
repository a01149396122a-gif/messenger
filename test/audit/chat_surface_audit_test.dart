// أداة تدقيق: كل عنصر قابل للمس في شاشة الشات والقوائم اللي بتفتح منها.
//
// مش اختبار بيفشل — أداة بتطبع سطر لكل عنصر:
//   A3|<case>|<item>|<token>|<detail>
// token = EFFECT / NO-EFFECT / THROW / ABSENT
//
// بيتشغل بـ: flutter test test/audit/chat_surface_audit_test.dart
//
// قائمة الرسالة بقت شريط أيقونات (تلميح كل أيقونة = اسم البند) + «⋮» لباقي
// البنود بأسمائها، فالأداة بتقرا من المكانين.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_media_bubble.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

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

/// بنستنى عدد فريمات محدود بدل pumpAndSettle: فقاعة صورة لسه بتحمّل بتفضل
/// تجدول فريمات (هيكل التحميل)، وpumpAndSettle بيضرب timeout عليها.
Future<void> _idle(WidgetTester tester, {int frames = 30}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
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
  Map<String, dynamic>? metadata,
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
      metadata: metadata,
    );

/// بيفتح الشات على رسالة واحدة ويرجّع الريبو.
Future<FakeRepository> _open(
  WidgetTester tester, {
  required ChatMessage message,
  ChatSummary? chat,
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
  await _idle(tester);
  return repo;
}

/// الضغط المطول على الرسالة اللي بنفتح قائمتها.
Future<void> _openMenu(WidgetTester tester, Finder anchor) async {
  await tester.longPress(anchor.first);
  await _settle(tester);
  await _idle(tester);
}

/// بيسكّر قايمة «⋮». الـbarrier بيغطي الشاشة، وبنضرب تحت على اليمين —
/// بعيد عن القايمة (فوق على الشمال في RTL) وعن كبسولة التفاعل (في النص).
Future<void> _closeOverflow(WidgetTester tester) async {
  final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;
  await tester.tapAt(Offset(screen.width - 6, screen.height - 6));
  await _idle(tester);
}

/// بيفتح «⋮» بتاعة شريط الأكشن (مش زرار الهيدر).
Future<bool> _openOverflow(WidgetTester tester) async {
  final Finder more = find.descendant(
    of: find.byType(MessageActionsOverlay),
    matching: find.byIcon(Icons.more_vert),
  );
  if (more.evaluate().isEmpty) return false;
  await tester.tap(more.first);
  await _idle(tester);
  return find.byType(PopupMenuItem<String>).evaluate().isNotEmpty;
}

/// بيدوس بند في القائمة: من الشريط لو موجود، وإلا بيفتح «⋮» الأول.
Future<void> _tapLabel(WidgetTester tester, String label) async {
  Finder target = messageMenuLabel(label);
  if (target.evaluate().isEmpty) {
    await _openOverflow(tester);
    target = messageMenuLabel(label);
  }
  await tester.tap(target.first);
  await _idle(tester);
}

/// بنود القائمة اللي فاتحة دلوقتي: تلميحات أيقونات الشريط + بنود «⋮».
Future<List<String>> _menuItems(WidgetTester tester) async {
  final out = <String>[];
  for (final e in find
      .descendant(
        of: find.byType(MessageActionsOverlay),
        matching: find.byType(IconButton),
      )
      .evaluate()) {
    final String? tip = (e.widget as IconButton).tooltip;
    if (tip != null && tip.isNotEmpty && tip != 'المزيد') out.add(tip);
  }
  if (await _openOverflow(tester)) {
    for (final e in find.byType(PopupMenuItem<String>).evaluate()) {
      final Widget? child = (e.widget as PopupMenuItem<String>).child;
      if (child is Text && (child.data ?? '').isNotEmpty) out.add(child.data!);
    }
    await _closeOverflow(tester);
  }
  return out;
}

/// البند موجود في القائمة؟ الشريط أو «⋮».
Future<bool> _present(WidgetTester tester, String label) async {
  if (messageMenuLabel(label).evaluate().isNotEmpty) return true;
  final bool opened = await _openOverflow(tester);
  final bool inOverflow = find.text(label).evaluate().isNotEmpty;
  if (opened) await _closeOverflow(tester);
  return inOverflow;
}

/// بيدوس عنصر في القائمة اللي فاتحة، ويطبع الأثر.
Future<void> _press(
  WidgetTester tester,
  String caseName,
  String label,
) async {
  final repo = _lastRepo!;
  final obs = _lastObs!;
  final before = _snapshot(tester, repo, obs);
  final callsBefore = repo.calls.length;
  String detail = '';
  Object? thrown;
  try {
    await _tapLabel(tester, label);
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
  required Finder anchor,
}) async {
  // 1) البنود اللي بتظهر فعلًا.
  var repo = await _open(tester, message: message, chat: chat);
  await _openMenu(tester, anchor);
  final items = await _menuItems(tester);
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
    await _idle(tester);
    _lastRepo = repo;
    _lastObs = obs;
    await _openMenu(tester, anchor);
    final present = await _present(tester, label);
    if (!present) {
      // ignore: avoid_print
      print('A3|$caseName|$label|ABSENT|مش موجود في القائمة');
    } else {
      await _press(tester, caseName, label);
    }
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
      anchor: find.textContaining('رسالتي'),
      expect: items,
    );
  });

  testWidgets('قائمة رسالة الطرف التاني', (tester) async {
    await _auditMenu(
      tester,
      'menu-theirs-text',
      message: _m(content: 'رسالة سارة', senderId: 'friend'),
      anchor: find.textContaining('رسالة سارة'),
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
      anchor: find.textContaining('قديمة'),
      expect: items,
    );
  });

  testWidgets('قائمة رسالة صورة', (tester) async {
    // صورة حقيقية: مسار في الميتاداتا، فبتترسم ChatImageBubble مش مربع مكسور.
    await _auditMenu(
      tester,
      'menu-image',
      message: _m(
        content: 'u/me/photo-1.png',
        type: 'image',
        metadata: <String, dynamic>{
          'path': 'u/me/photo-1.png',
          'name': 'photo-1.png',
          'mime': 'image/png',
          'size': 2048,
          'width': 240,
          'height': 180,
        },
      ),
      anchor: find.byType(ChatImageBubble),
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
      // نص الفقاعة المحذوفة `kDeletedMessageText` = «تم حذف هذه الرسالة».
      anchor: find.textContaining('تم حذف هذه الرسالة'),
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
    await _openMenu(tester, find.textContaining('ضاف سارة'));
    final items = await _menuItems(tester);
    // ignore: avoid_print
    print('A3|menu-system|(البنود)|LIST|${items.join(' / ')}');
  });

  testWidgets('قائمة رسالة حد تاني وأنا أدمن في جروب', (tester) async {
    await _auditMenu(
      tester,
      'menu-group-admin',
      message: _m(content: 'كلام سارة', senderId: 'friend'),
      chat: groupChat(),
      anchor: find.textContaining('كلام سارة'),
      expect: items,
    );
  });
}
