// أداة تدقيق: الأسطح اللي بتفتح بعد لمسة — شريط التفاعل، وضع التحديد،
// قائمة خيارات المحادثة، شيت الإرفاق، والكومبوزر.
//
// نفس صيغة الملف التاني: A3|<case>|<item>|<token>|<detail>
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
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) => pushes++;
}

String _snap(WidgetTester tester, FakeRepository repo, _Obs obs) {
  final texts = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final d = (e.widget as Text).data;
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

Future<FakeRepository> _openChat(
  WidgetTester tester, {
  ChatSummary? chat,
  List<ChatMessage>? messages,
  _Obs? obs,
}) async {
  final c = chat ?? directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[c, directChat(id: 'chat-2')],
    messages: <String, List<ChatMessage>>{
      c.id: messages ??
          <ChatMessage>[
            ChatMessage(
              id: 'm1',
              chatId: c.id,
              seq: 1,
              senderId: 'friend',
              content: 'أهلاً بيك',
              type: 'text',
              createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
            ),
          ],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    navigatorObservers: <NavigatorObserver>[obs ?? _Obs()],
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(repository: repo, me: repo.me, chat: c),
  ));
  await _settle(tester);
  await tester.pumpAndSettle();
  return repo;
}

void _line(String c, String item, String token, String detail) {
  // ignore: avoid_print
  print('A3|$c|$item|$token|$detail');
}

/// بيسجّل أثر دوسة واحدة.
Future<void> _tapAndReport(
  WidgetTester tester,
  FakeRepository repo,
  _Obs obs,
  String caseName,
  String item,
  Finder target,
) async {
  final before = _snap(tester, repo, obs);
  final callsBefore = repo.calls.length;
  String detail = '';
  Object? thrown;
  try {
    await tester.tap(target, warnIfMissed: false);
    await _settle(tester);
  } catch (e) {
    thrown = e;
  }
  final late = tester.takeException();
  final after = _snap(tester, repo, obs);
  final newCalls = repo.calls.sublist(
      callsBefore.clamp(0, repo.calls.length), repo.calls.length);
  if (thrown != null || late != null) {
    _line(caseName, item, 'THROW', '${(thrown ?? late).runtimeType}');
    return;
  }
  if (newCalls.isNotEmpty) detail = 'calls:${newCalls.join(',')}';
  final changed = before != after;
  if (changed && detail.isEmpty) {
    final b = before.split('|');
    final a = after.split('|');
    final parts = <String>[];
    if (b[0] != a[0]) parts.add('nav:${b[0]}->${a[0]}');
    if (b[1] != a[1]) parts.add('overlay:${b[1]}->${a[1]}');
    if (b[3] != a[3]) parts.add('text-changed');
    detail = parts.isEmpty ? 'state-changed' : parts.join(',');
  }
  _line(caseName, item, changed || newCalls.isNotEmpty ? 'EFFECT' : 'NO-EFFECT',
      detail);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('شريط التفاعل السريع', (tester) async {
    final obs = _Obs();
    final repo = await _openChat(tester, obs: obs);
    await tester.longPress(find.text('أهلاً بيك'));
    await _settle(tester);
    await tester.pumpAndSettle();
    for (final emoji in <String>['❤️', '👍', '😂', '😮', '😢', '🙏']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final r2 = await _openChat(tester, obs: obs);
      await tester.longPress(find.text('أهلاً بيك'));
      await _settle(tester);
      await tester.pumpAndSettle();
      final target = find.text(emoji);
      if (target.evaluate().isEmpty) {
        _line('reaction-bar', emoji, 'ABSENT', 'مش في الشريط');
        continue;
      }
      await _tapAndReport(
          tester, r2, obs, 'reaction-bar', emoji, target.last);
    }
  });

  testWidgets('وضع التحديد وشريط أوامره', (tester) async {
    final obs = _Obs();
    final repo = await _openChat(tester, obs: obs);
    await tester.longPress(find.text('أهلاً بيك'));
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد رسايل'));
    await _settle(tester);
    await tester.pumpAndSettle();
    _line('selection', '(العنوان)', 'STATE',
        find.textContaining('محدد').evaluate().isEmpty ? 'مفيش عنوان' : 'عنوان محدد');
    for (final tip in <String>['نسخ', 'حفظ', 'حذف']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final r2 = await _openChat(tester, obs: obs);
      await tester.longPress(find.text('أهلاً بيك'));
      await _settle(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تحديد رسايل'));
      await _settle(tester);
      await tester.pumpAndSettle();
      final t = find.byTooltip(tip);
      if (t.evaluate().isEmpty) {
        _line('selection', tip, 'ABSENT', 'الزرار مش في الهيدر');
        continue;
      }
      await _tapAndReport(tester, r2, obs, 'selection', tip, t.first);
    }
  });

  testWidgets('قائمة خيارات المحادثة', (tester) async {
    final obs = _Obs();
    final repo = await _openChat(tester, obs: obs);
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await _settle(tester);
    await tester.pumpAndSettle();
    final items = <String>[];
    for (final e in find.byType(PopupMenuItem<String>).evaluate()) {
      final child = (e.widget as PopupMenuItem<String>).child;
      if (child is Text && (child.data ?? '').isNotEmpty) items.add(child.data!);
    }
    _line('chat-menu', '(البنود)', 'LIST', items.join(' / '));
    for (final label in items) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final r2 = await _openChat(tester, obs: obs);
      await tester.tap(find.byTooltip('خيارات المحادثة'));
      await _settle(tester);
      await tester.pumpAndSettle();
      await _tapAndReport(
          tester, r2, obs, 'chat-menu', label, find.text(label).last);
    }
  });

  testWidgets('شيت الإرفاق', (tester) async {
    final obs = _Obs();
    final repo = await _openChat(tester, obs: obs);
    await tester.tap(find.byTooltip('مرفقات'));
    await _settle(tester);
    await tester.pumpAndSettle();
    final labels = <String>[];
    for (final t in find.byType(Text).evaluate()) {
      final d = (t.widget as Text).data;
      if (d != null && d.trim().isNotEmpty) labels.add(d.trim());
    }
    _line('attach-sheet', '(البنود)', 'LIST', labels.join(' / '));
    for (final label in <String>[
      'صورة من المعرض',
      'التقاط صورة',
      'فيديو من المعرض',
      'تصوير فيديو',
      'ملف',
      'ملصق',
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final r2 = await _openChat(tester, obs: obs);
      await tester.tap(find.byTooltip('مرفقات'));
      await _settle(tester);
      await tester.pumpAndSettle();
      final f = find.text(label);
      if (f.evaluate().isEmpty) {
        _line('attach-sheet', label, 'ABSENT', 'مش في الشيت');
        continue;
      }
      await _tapAndReport(tester, r2, obs, 'attach-sheet', label, f.last);
    }
  });

  testWidgets('الكومبوزر', (tester) async {
    final obs = _Obs();
    final repo = await _openChat(tester, obs: obs);
    // إرسال نص
    await tester.enterText(find.byType(TextField).first, 'تجربة');
    await _settle(tester);
    await _tapAndReport(tester, repo, obs, 'composer', 'إرسال', find.byIcon(Icons.send_rounded).first);
    // المايك
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final r2 = await _openChat(tester, obs: obs);
    _line('composer', '(قبل المايك)', 'STATE',
        find.byIcon(Icons.mic_rounded).evaluate().isNotEmpty ? 'المايك ظاهر' : 'المايك مش ظاهر');
    final mic = find.byIcon(Icons.mic_rounded);
    if (mic.evaluate().isNotEmpty) {
      await _tapAndReport(tester, r2, obs, 'composer', 'المايك', mic.first);
      _line('composer', '(بعد المايك)', 'STATE',
          find.textContaining('جاري التسجيل').evaluate().isNotEmpty ||
                  find.byIcon(Icons.stop).evaluate().isNotEmpty ||
                  find.byIcon(Icons.delete).evaluate().isNotEmpty
              ? 'شريط التسجيل ظهر'
              : 'مفيش شريط تسجيل');
    }
  });

  testWidgets('زرار الكاميرا وزرار الملصقات', (tester) async {
    final obs = _Obs();
    for (final tip in <String>['كاميرا', 'ملصقات وإيموجي']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final repo = await _openChat(tester, obs: obs);
      final t = find.byTooltip(tip);
      if (t.evaluate().isEmpty) {
        _line('composer-icons', tip, 'ABSENT', 'الزرار مش موجود');
        continue;
      }
      await _tapAndReport(tester, repo, obs, 'composer-icons', tip, t.first);
      final sheetLabels = <String>[];
      for (final e in find.byType(Text).evaluate()) {
        final d = (e.widget as Text).data;
        if (d != null && d.trim().isNotEmpty) sheetLabels.add(d.trim());
      }
      _line('composer-icons', '$tip (اللي فتح)', 'STATE',
          sheetLabels.take(6).join(' / '));
    }
  });
}

FakeRepository? _lastRepo;
