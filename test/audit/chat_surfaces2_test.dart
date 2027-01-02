// أداة تدقيق: الأسطح اللي بتفتح بعد لمسة — شريط التفاعل، وضع التحديد،
// قائمة خيارات المحادثة، شرائح المرفقات، والكومبوزر.
//
// نفس صيغة الملف التاني: A3|<case>|<item>|<token>|<detail>
//
// **الأداة بتفشل لو العنصر اللي بتقيسه مش موجود**: البند اللي المفروض يبقى
// في الواجهة وبيطلع ABSENT معناه إن الأداة بتقيس حاجة مش موجودة، وده فشل
// مش سطر في اللوج. ABSENT مسموح بس للبنود اللي بنقول صريح إنها مش متوقعة
// (زي «تعديل» على رسالة صورة).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

class _Obs extends NavigatorObserver {
  int pushes = 0;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) => pushes++;
}

/// آخر نص اتكتب في الحافظة (من الـmock).
String? _clipboard;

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

/// حالة سطح التسجيل زي ما بيبان للمستخدم.
String _recordingShown(WidgetTester tester) {
  if (find.byIcon(Icons.fiber_manual_record).evaluate().isNotEmpty ||
      find.textContaining('جاري التسجيل').evaluate().isNotEmpty) {
    return 'شريط التسجيل ظاهر';
  }
  if (find.byIcon(Icons.stop).evaluate().isNotEmpty ||
      find.byIcon(Icons.delete).evaluate().isNotEmpty) {
    return 'أزرار التسجيل ظاهرة';
  }
  return 'مفيش شريط تسجيل';
}

/// بيدخل وضع التحديد من مكانه الحقيقي: ضغط مطول ← «⋮» ← «تحديد رسايل».
Future<void> _enterSelection(WidgetTester tester) async {
  await tester.longPress(find.text('أهلاً بيك'));
  await _settle(tester);
  await tester.pumpAndSettle();
  await tapMessageMenuLabel(tester, 'تحديد رسايل');
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// بيفتح شرائح المرفقات. السنيك-بار «مفيش نت» بيقعد فوق الكومبوزر ويغطي
/// الشرائح، فبنستناه يمشي الأول.
Future<void> _openChips(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('مرفقات'));
  await _settle(tester);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _clipboard = null;
  });

  testWidgets('شريط التفاعل السريع', (tester) async {
    final obs = _Obs();
    await _openChat(tester, obs: obs);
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
      expect(target, findsWidgets,
          reason: 'الإيموجي «$emoji» مش في كبسولة التفاعل');
      if (target.evaluate().isEmpty) {
        _line('reaction-bar', emoji, 'ABSENT', 'مش في الشريط');
        continue;
      }
      await _tapAndReport(
          tester, r2, obs, 'reaction-bar', emoji, target.last);
    }
  });

  testWidgets('وضع التحديد وشريط أوامره', (tester) async {
    // الحافظة: من غير mock، نداء Clipboard.setData مابيرجعش في التست،
    // فزرار «نسخ» بيبان كأنه ماعملش حاجة.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          _clipboard =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final obs = _Obs();
    await _openChat(tester, obs: obs);
    // «تحديد رسايل» بقت في قايمة «⋮» بتاعة شريط الأكشن، مش في الشريط.
    await _enterSelection(tester);
    final hasTitle = find.textContaining('محدد').evaluate().isNotEmpty;
    _line('selection', '(العنوان)', 'STATE',
        hasTitle ? 'عنوان محدد' : 'مفيش عنوان');
    expect(hasTitle, isTrue, reason: 'وضع التحديد مفتحش من «تحديد رسايل»');
    for (final tip in <String>['نسخ', 'حفظ', 'حذف']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final r2 = await _openChat(tester, obs: obs);
      await _enterSelection(tester);
      final t = find.byTooltip(tip);
      expect(t, findsWidgets, reason: 'الزرار «$tip» مش في هيدر التحديد');
      if (t.evaluate().isEmpty) {
        _line('selection', tip, 'ABSENT', 'الزرار مش في الهيدر');
        continue;
      }
      await _tapAndReport(tester, r2, obs, 'selection', tip, t.first);
      if (tip == 'نسخ') {
        _line('selection', 'نسخ (الحافظة)', 'STATE', _clipboard ?? 'فاضية');
        expect(_clipboard, isNotNull, reason: '«نسخ» ماحطش حاجة في الحافظة');
      }
    }
  });

  testWidgets('قائمة خيارات المحادثة', (tester) async {
    final obs = _Obs();
    await _openChat(tester, obs: obs);
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await _settle(tester);
    await tester.pumpAndSettle();
    // البند بقى `Row` جواه `Text` (مش `Text` مباشرة) بعد ما اتضاف سهم
    // القائمة الفرعية، فبناخد النصوص من جوه كل بند.
    final items = find
        .descendant(
          of: find.byType(PopupMenuItem<String>),
          matching: find.byType(Text),
        )
        .evaluate()
        .map((e) => ((e.widget as Text).data ?? '').trim())
        .where((s) => s.isNotEmpty)
        .toList();
    _line('chat-menu', '(البنود)', 'LIST', items.join(' / '));
    expect(items, isNotEmpty, reason: 'قايمة «خيارات المحادثة» فتحت فاضية');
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

  testWidgets('شرائح المرفقات', (tester) async {
    final obs = _Obs();
    await _openChat(tester, obs: obs);
    await _openChips(tester);
    final labels = <String>[];
    for (final t in find.byType(Text).evaluate()) {
      final d = (t.widget as Text).data;
      if (d != null && d.trim().isNotEmpty) labels.add(d.trim());
    }
    _line('attach-chips', '(البنود)', 'LIST', labels.join(' / '));
    // الشيت القديم («إرفاق» + صفوفه الستة) مش موجود في الواجهة خلاص.
    expect(find.text('إرفاق'), findsNothing,
        reason: 'في شيت مرفقات قديم لسه بيرسم');
    // الليبلات الحالية من `attach_sheet.dart:_spec`.
    for (final label in <String>['الصور ومقاطع الفيديو', 'مستند', 'الكاميرا']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final r2 = await _openChat(tester, obs: obs);
      await _openChips(tester);
      final f = find.text(label);
      expect(f, findsWidgets, reason: 'شريحة «$label» مش موجودة');
      if (f.evaluate().isEmpty) {
        _line('attach-chips', label, 'ABSENT', 'مش في الشرائح');
        continue;
      }
      await _tapAndReport(tester, r2, obs, 'attach-chips', label, f.last);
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
    await _openChat(tester, obs: obs);
    _line('composer', '(قبل المايك)', 'STATE',
        find.byIcon(Icons.mic_rounded).evaluate().isNotEmpty ? 'المايك ظاهر' : 'المايك مش ظاهر');
    final mic = find.byIcon(Icons.mic_rounded);
    expect(mic, findsWidgets, reason: 'زر المايك مش ظاهر');
    if (mic.evaluate().isNotEmpty) {
      // المايك مش زرار نقرة: الكنترولر بيبدأ التسجيل على الضغط المستمر
      // (VoiceRecordHost بيسمع النزول على الشريط كله)، فبنقيس الإيماءة
      // الحقيقية — نزول، استنى، رفع.
      final gesture = await tester.startGesture(tester.getCenter(mic.first));
      await tester.pump(const Duration(milliseconds: 600));
      final holding = _recordingShown(tester);
      _line('composer', '(المايك مضغوط)', 'STATE', holding);
      await gesture.up();
      await _settle(tester);
      _line('composer', '(بعد ما سبت المايك)', 'STATE', _recordingShown(tester));
      _line('composer', 'المايك',
          holding == 'مفيش شريط تسجيل' ? 'NO-EFFECT' : 'EFFECT', holding);
      expect(holding, isNot('مفيش شريط تسجيل'),
          reason: 'الضغط المستمر على المايك مافتحش شريط تسجيل');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('زرار الكاميرا وزرار الملصقات', (tester) async {
    final obs = _Obs();
    for (final tip in <String>['كاميرا', 'ملصقات وإيموجي']) {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      final repo = await _openChat(tester, obs: obs);
      final t = find.byTooltip(tip);
      expect(t, findsWidgets, reason: 'الزرار «$tip» مش موجود في الكومبوزر');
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

