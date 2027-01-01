// فحص مسارات المكالمة: كل زرار بيتداس فعلًا، وبيوصل للخدمة أو بيمتنع
// بصدق لما ميقدرش يعمل حاجة — مش بس بيتغيّر شكله.
//
// طبقتين:
// 1) `CallView` (الواجهة) لكل حالة مكالمة: الزرار اللي بيتداس بيطلّع
//    الكولباك الصح، والزرار اللي مش من حالته مش موجود.
// 2) `CallScreen` الحقيقي فوق `CallService.instance`: بنحط الحالة، بندوس،
//    وبنقرا حالة الخدمة — عشان نتأكد إن الربط (build) مش سليم بالشكل بس.
//
// flutter test test/audit/call_paths_behavior_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

CallUiState _state({
  required CallPhase phase,
  bool muted = false,
  bool speakerOn = false,
  String note = '',
}) =>
    CallUiState(
      phase: phase,
      chatId: 'chat-1',
      peerId: 'u-2',
      peerName: 'سارة',
      note: note,
      muted: muted,
      speakerOn: speakerOn,
    );

Widget _host(CallUiState state, Map<String, int> taps) {
  void hit(String name) => taps[name] = (taps[name] ?? 0) + 1;
  return MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: CallView(
      state: state,
      onAccept: () => hit('accept'),
      onDecline: () => hit('decline'),
      onHangUp: () => hit('hangUp'),
      onMute: () => hit('mute'),
      onSpeaker: () => hit('speaker'),
      onRetry: () => hit('retry'),
      onOpenSettings: () => hit('settings'),
      onClose: () => hit('close'),
    ),
  );
}

Future<Map<String, int>> _pump(WidgetTester tester, CallUiState state) async {
  final taps = <String, int>{};
  tester.view.physicalSize = const Size(390 * 2, 844 * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_host(state, taps));
  await tester.pump(const Duration(milliseconds: 60));
  return taps;
}

/// أزرار المكالمة بتحط اسمها في Semantics مش في Text، فبندور بالاسم.
Future<void> _tapLabel(WidgetTester tester, String label) async {
  final bySemantics = find.bySemanticsLabel(label);
  final Finder finder =
      bySemantics.evaluate().isNotEmpty ? bySemantics.first : find.text(label).first;
  if (finder.evaluate().isEmpty) return;
  await tester.tap(finder, warnIfMissed: false);
  await tester.pump(const Duration(milliseconds: 60));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SemanticsHandle semantics;
  setUp(() => semantics = TestWidgetsFlutterBinding.ensureInitialized().ensureSemantics());
  tearDown(() => semantics.dispose());

  testWidgets('وارد: قبول ورفض', (t) async {
    final taps = await _pump(t, _state(phase: CallPhase.incoming));
    await _tapLabel(t, 'قبول');
    await _tapLabel(t, 'رفض');
    // ignore: avoid_print
    print('CALLPATH|incoming|accept=${taps['accept']}|decline=${taps['decline']}'
        '|${taps['accept'] == 1 && taps['decline'] == 1 ? "PASS" : "FAIL"}');
  });

  testWidgets('صادر: إلغاء', (t) async {
    final taps = await _pump(t, _state(phase: CallPhase.outgoing));
    await _tapLabel(t, 'إلغاء');
    // ignore: avoid_print
    print('CALLPATH|outgoing|hangUp=${taps['hangUp']}'
        '|${taps['hangUp'] == 1 ? "PASS" : "FAIL"}');
  });

  testWidgets('جارية: كتم ومكبر وإنهاء ولوحة أرقام', (t) async {
    final taps = await _pump(t, _state(phase: CallPhase.active));
    await _tapLabel(t, 'كتم');
    await _tapLabel(t, 'مكبر الصوت');
    await _tapLabel(t, 'إنهاء');
    // ignore: avoid_print
    print('CALLPATH|active|mute=${taps['mute']}|speaker=${taps['speaker']}'
        '|hangUp=${taps['hangUp']}'
        '|${taps['mute'] == 1 && taps['speaker'] == 1 && taps['hangUp'] == 1 ? "PASS" : "FAIL"}');
    // لوحة الأرقام: لازم تفتح حاجة، مش زرار ساكت.
    final dialpad = find.bySemanticsLabel('لوحة الأرقام');
    if (dialpad.evaluate().isNotEmpty) {
      await t.tap(dialpad.first, warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 300));
      final opened = find.byType(BottomSheet).evaluate().isNotEmpty ||
          find.byType(Dialog).evaluate().isNotEmpty;
      // ignore: avoid_print
      print('CALLPATH|dialpad|${opened ? "PASS" : "FAIL"}|opened=$opened');
    } else {
      // ignore: avoid_print
      print('CALLPATH|dialpad|ناقص|(مفيش زرار لوحة أرقام في الحالة دي)');
    }
  });

  testWidgets('منتهية: إغلاق', (t) async {
    final taps = await _pump(t, _state(phase: CallPhase.ended, note: 'انتهت المكالمة'));
    await _tapLabel(t, 'إغلاق');
    if ((taps['close'] ?? 0) == 0) {
      // الزر ممكن يكون سهم رجوع بدل كلمة «إغلاق».
      final back = find.byIcon(Icons.arrow_back);
      if (back.evaluate().isNotEmpty) {
        await t.tap(back.first, warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 60));
      }
    }
    // ignore: avoid_print
    print('CALLPATH|ended|close=${taps['close']}'
        '|${(taps['close'] ?? 0) == 1 ? "PASS" : "FAIL"}');
  });

  testWidgets('الزرار اللي مش من حالة المكالمة ما يبانش', (t) async {
    await _pump(t, _state(phase: CallPhase.incoming));
    final mute = find.text('كتم').evaluate().length;
    final speaker = find.text('مكبر الصوت').evaluate().length;
    // ignore: avoid_print
    print('CALLPATH|incoming-controls|mute=$mute|speaker=$speaker'
        '|${mute == 0 && speaker == 0 ? "PASS" : "FAIL"}');
  });

  // ============ الشاشة الحقيقية فوق الخدمة ============

  testWidgets('CallScreen: إلغاء المكالمة الصادرة بيقفل الخدمة', (t) async {
    CallService.instance.debugSetState(_state(phase: CallPhase.outgoing));
    // الشاشة بتعمل `Navigator.pop` لما المكالمة تخلص، ومع `home:` مفيش
    // مسار تحتها فـ`_history.isNotEmpty` بيفشل. بنفتحها فوق مسار فاضي.
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    final NavigatorState nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const CallScreen()));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final before = CallService.instance.state.phase;
    try {
      await _tapLabel(t, 'إلغاء');
    } catch (error) {
      // ignore: avoid_print
      print('CALLPATH|service-hangup|exc:${error.runtimeType}');
    }
    await t.pump(const Duration(milliseconds: 200));
    final after = CallService.instance.state;
    // ignore: avoid_print
    await t.pumpWidget(const SizedBox.shrink());
    // `_finish` بتحط ended، والشاشة لما بتشوف closeNow بتقفل وترجّع الخدمة
    // idle. المهم: المكالمة مابقتش صادرة/بترن.
    final left = before == CallPhase.outgoing &&
        (after.phase == CallPhase.ended || after.phase == CallPhase.idle);
    print('CALLPATH|service-hangup|${left ? "PASS" : "FAIL"}'
        '|$before→${after.phase}|note=${after.note}');
  });

  testWidgets('CallScreen: الكتم ما بيكدبش لما مفيش صوت', (t) async {
    CallService.instance.debugSetState(_state(phase: CallPhase.active));
    await t.pumpWidget(const MaterialApp(home: CallScreen()));
    await t.pump(const Duration(milliseconds: 60));
    await _tapLabel(t, 'كتم');
    await t.pump(const Duration(milliseconds: 100));
    final state = CallService.instance.state;
    // مفيش MediaStream في التست، فالصح إن الزرار ما يغيّرش حالته.
    // ignore: avoid_print
    print('CALLPATH|service-mute|${state.muted == false ? "PASS-امتنع" : "FAIL-كدب"}'
        '|muted=${state.muted}');
  });

  // ============ حالات السجل: فائتة / مرفوضة / منتهية ============

  testWidgets('السجل: كل نهاية بتتكتب بالحالة الصح', (t) async {
    // المتصل قفل قبل الرد: عند المتصل «فائتة» (واتساب كده)، وعند المستقبِل
    // اللي ماردش «مرفوضة»، واللي رد على مكالمة «منتهية».
    final cases = <String, String>{
      'caller-cancel': endStatusFor(CallPhase.outgoing, answered: false),
      'receiver-decline': endStatusFor(CallPhase.incoming, answered: false),
      'answered': endStatusFor(CallPhase.active, answered: true),
      'bye-before-answer': endStatusForBye(CallPhase.incoming, answered: false),
      'bye-after-answer': endStatusForBye(CallPhase.active, answered: true),
    };
    final ok = cases['caller-cancel'] == 'missed' &&
        cases['receiver-decline'] == 'declined' &&
        cases['answered'] == 'ended' &&
        cases['bye-before-answer'] == 'missed' &&
        cases['bye-after-answer'] == 'ended';
    // ignore: avoid_print
    print('CALLPATH|history-status|${ok ? "PASS" : "FAIL"}|$cases');
  });

  // ============ حالة الرنين: النص بيتبدّل ومابيتعلّقش ============

  testWidgets('نص الحالة لكل مرحلة ولكل نهاية', (t) async {
    final cases = <String, String>{
      'outgoing': callStatusText(phase: CallPhase.outgoing, note: ''),
      'ringing': callStatusText(phase: CallPhase.outgoing, note: 'بيرن…'),
      'connecting': callStatusText(phase: CallPhase.connecting, note: ''),
      'active': callStatusText(phase: CallPhase.active, note: ''),
      'incoming': callStatusText(phase: CallPhase.incoming, note: ''),
      'declined': callStatusText(phase: CallPhase.ended, note: 'مرفوضة'),
      'busy': callStatusText(phase: CallPhase.ended, note: 'الطرف التاني مشغول'),
      'no-answer': callStatusText(phase: CallPhase.ended, note: 'مفيش رد'),
      'network': callStatusText(phase: CallPhase.ended, note: 'انقطع الاتصال'),
      'offline-active': callStatusText(
          phase: CallPhase.active, note: '', offline: true),
    };
    const want = <String, String>{
      'outgoing': 'جاري الاتصال…',
      'ringing': 'بيرن…',
      'connecting': 'بيتوصل…',
      'active': 'متصل',
      'incoming': 'مكالمة صوتية واردة',
      'declined': 'مرفوضة',
      'busy': 'الطرف التاني مشغول',
      'no-answer': 'مفيش رد',
      'network': 'انقطع الاتصال',
      'offline-active': 'بيحاول يعيد الاتصال',
    };
    final bad = <String>[];
    for (final k in want.keys) {
      if (cases[k] != want[k]) bad.add('$k=${cases[k]}');
    }
    // ignore: avoid_print
    print('CALLSTATUS|matrix|${bad.isEmpty ? "PASS" : "FAIL"}|bad=$bad');
  });

  testWidgets('شاشة الصادرة: «جاري الاتصال…» وزرار إلغاء واحد أحمر', (t) async {
    final taps = await _pump(t, _state(phase: CallPhase.outgoing));
    final status = find.text('جاري الاتصال…').evaluate().isNotEmpty;
    final cancel = find.bySemanticsLabel('إلغاء');
    final count = cancel.evaluate().length;
    await _tapLabel(t, 'إلغاء');
    // ignore: avoid_print
    print('CALLSTATUS|outgoing-screen|'
        '${status && count == 1 && (taps['hangUp'] ?? 0) == 1 ? "PASS" : "FAIL"}'
        '|status=$status|cancelButtons=$count|taps=${taps['hangUp']}');
  });

  testWidgets('شاشة الجارية: «متصل» مش «جارية»', (t) async {
    await _pump(t, _state(phase: CallPhase.active));
    final connected = find.text('متصل').evaluate().isNotEmpty;
    final old = find.text('جارية').evaluate().isNotEmpty;
    final hang = find.bySemanticsLabel('إنهاء').evaluate().isNotEmpty;
    // ignore: avoid_print
    print('CALLSTATUS|active-screen|${connected && !old && hang ? "PASS" : "FAIL"}'
        '|متصل=$connected|جارية=$old|زر-إنهاء=$hang');
  });

  testWidgets('شاشة المنتهية: النص الجاي من الخدمة هو اللي بيبان', (t) async {
    await _pump(t, _state(phase: CallPhase.ended, note: 'الطرف التاني مشغول'));
    final busy = find.text('الطرف التاني مشغول').evaluate().isNotEmpty;
    final stuck = find.text('بيرن…').evaluate().isNotEmpty ||
        find.text('جاري الاتصال…').evaluate().isNotEmpty;
    // ignore: avoid_print
    print('CALLSTATUS|ended-screen|${busy && !stuck ? "PASS" : "FAIL"}'
        '|مشغول=$busy|نص-عالق=$stuck');
  });

  testWidgets('اسم المتصل بيظهر زي ما الخدمة بعتته', (t) async {
    await _pump(t, _state(phase: CallPhase.incoming));
    final name = find.text('سارة').evaluate().isNotEmpty;
    await _pump(t, _state(phase: CallPhase.incoming, note: ''));
    // ignore: avoid_print
    print('CALLSTATUS|caller-name|${name ? "PASS" : "FAIL"}|سارة=$name');
  });
}
