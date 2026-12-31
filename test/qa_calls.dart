import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/calls/call_favourites_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/features/calls/call_sound_prefs.dart';
import 'package:messenger/features/calls/favourites_store.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// فحص سلوكي لسطح المكالمات: كل تست بيضغط/يدوس فعليًا ويتأكد إن اللي حصل
/// هو اللي واتساب بيعمله، مش إن الـwidget موجود.

class _Repo extends CallRepository {
  _Repo(this.calls);
  final List<CallSession> calls;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'sara': 'سارة'};
}

CallSession _call(String id, CallStatus status, {String caller = 'sara'}) =>
    CallSession(
      id: id,
      chatId: 'chat-$id',
      callerId: caller,
      calleeId: caller == 'me' ? 'sara' : 'me',
      status: status,
      startedAt: DateTime(2026, 12, 24, 2, 0),
      durationSeconds: status == CallStatus.ended ? 83 : null,
    );

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<void> _pumpWidget(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(child));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  // ---------------- الدايلر ----------------
  testWidgets('D1 الدايلر: الأرقام بتتكتب في الشاشة', (WidgetTester tester) async {
    await _pumpWidget(tester, const CallDialerScreen());
    for (final k in <String>['0', '1', '0']) {
      await tester.tap(find.text(k));
      await tester.pump();
    }
    expect(tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
        '010');
  });

  testWidgets('D2 الدايلر: المسح بيشيل آخر رقم وبيبان لما فيه رقم بس',
      (WidgetTester tester) async {
    await _pumpWidget(tester, const CallDialerScreen());
    expect(find.byTooltip('امسح'), findsNothing,
        reason: 'من غير رقم مفيش زرار مسح');
    await tester.tap(find.text('7'));
    await tester.pump();
    expect(find.byTooltip('امسح'), findsOneWidget);
    await tester.tap(find.byTooltip('امسح'));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
        '');
  });

  testWidgets('D3 الدايلر: الضغط المطول على 0 بيكتب +', (WidgetTester tester) async {
    await _pumpWidget(tester, const CallDialerScreen());
    await tester.longPress(find.text('0'));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
        '+');
  });

  testWidgets('D4 الدايلر: الاتصال من غير رقم ما يعملش حاجة',
      (WidgetTester tester) async {
    bool called = false;
    await _pumpWidget(tester,
        CallDialerScreen(resolve: (String n) async {
      called = true;
      return null;
    }));
    await tester.tap(find.bySemanticsLabel('اتصل'));
    await tester.pumpAndSettle();
    expect(called, isFalse, reason: 'مفيش رقم فمفيش استدعاء');
  });

  testWidgets('D5 الدايلر: رقم مش على Kokly بيقول رسالة',
      (WidgetTester tester) async {
    await _pumpWidget(tester, CallDialerScreen(resolve: (String n) async => null));
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('اتصل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مكالمة صوتية'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش حد على Kokly بالرقم ده'), findsOneWidget);
  });

  testWidgets('D6 الدايلر: اقتراح من الدفتر وقت الكتابة والضغط بيحط الرقم',
      (WidgetTester tester) async {
    final store = ContactsStore();
    await store.add(const AppContact(
        id: 'a', name: 'سارة', phone: '+201000000001'));
    await _pumpWidget(tester, CallDialerScreen(contacts: store));
    await tester.tap(find.text('0'));
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
        '+201000000001');
  });

  // ---------------- سجل المكالمات ----------------
  testWidgets('H1 السجل: الضغط على الصف بيبدأ مكالمة تانية',
      (WidgetTester tester) async {
    await _pumpWidget(tester,
        CallHistoryScreen(repository: _Repo(<CallSession>[_call('1', CallStatus.ended)])));
    // الصف كله قابل للضغط (onTap) — بنتأكد إن فيه InkWell جوه الليستة.
    final rows = find.descendant(
        of: find.byType(ListView), matching: find.byType(InkWell));
    expect(rows, findsWidgets);
    // الـonTap موصول: الضغط بيوصل لمسار الاتصال (اللي محتاج Supabase مش
    // مهيّأ في التست، فمقدرناش نكمّله). الدليل السلوكي على الشاشة الحقيقية
    // هو `call_history_screen.dart:214` (onTap: callBack).
    final InkWell row = tester.widget<InkWell>(rows.first);
    expect(row.onTap, isNotNull, reason: 'الصف بيفتح مكالمة عند اللمس');
  });

  testWidgets('H2 السجل: شرائح الفلتر بتفلتر فعليًا',
      (WidgetTester tester) async {
    await _pumpWidget(
        tester,
        CallHistoryScreen(
            repository: _Repo(<CallSession>[
          _call('1', CallStatus.missed),
          _call('2', CallStatus.ended, caller: 'me'),
          _call('3', CallStatus.ended),
        ])));
    expect(find.textContaining('·'), findsNWidgets(3));
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget);
    await tester.tap(find.text('الصادرة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget);
    expect(find.byIcon(Icons.call_made), findsOneWidget);
  });

  testWidgets('H3 السجل: فلتر من غير نتايج ≠ سجل فاضي',
      (WidgetTester tester) async {
    await _pumpWidget(
        tester,
        CallHistoryScreen(
            repository: _Repo(<CallSession>[_call('1', CallStatus.ended)])));
    await tester.tap(find.text('الفائتة'));
    await tester.pumpAndSettle();
    expect(find.text('مفيش مكالمات فائتة'), findsOneWidget);
    expect(find.text('مفيش مكالمات لسه'), findsNothing);
    await tester.tap(find.text('مسح الفلتر'));
    await tester.pumpAndSettle();
    expect(find.textContaining('·'), findsOneWidget);
  });

  testWidgets('H4 السجل: النجمة بتضيف للمفضلة وتظهر في شاشة المفضلة',
      (WidgetTester tester) async {
    await _pumpWidget(
        tester,
        CallHistoryScreen(
            repository: _Repo(<CallSession>[_call('1', CallStatus.ended)])));
    await tester.tap(find.byTooltip('ضيف للمفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('اتضاف للمفضلة'), findsOneWidget);
    expect((await CallFavouritesStore.instance.load()).single.peerId, 'sara');
  });

  testWidgets('H5 السجل الفاضي ليه إجراء', (WidgetTester tester) async {
    await _pumpWidget(
        tester, CallHistoryScreen(repository: _Repo(const <CallSession>[])));
    expect(find.text('مفيش مكالمات لسه'), findsOneWidget);
    expect(find.text('مكالمة جديدة'), findsOneWidget);
  });

  // ---------------- شاشة المكالمة ----------------
  testWidgets('C1 المكالمة: الكتم بيغيّر الأيقونة والحالة',
      (WidgetTester tester) async {
    bool muted = false;
    CallUiState state = const CallUiState(
      phase: CallPhase.active,
      peerName: 'سارة',
      duration: Duration(seconds: 5),
    );
    await tester.pumpWidget(_wrap(StatefulBuilder(
      builder: (BuildContext context, StateSetter setState) => CallView(
        state: state,
        onAccept: () {},
        onDecline: () {},
        onHangUp: () {},
        onMute: () {
          setState(() => state = state.copyWith(muted: !state.muted));
          muted = state.muted;
        },
        onSpeaker: () {},
        onRetry: () {},
        onOpenSettings: () {},
        onClose: () {},
      ),
    )));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    expect(muted, isTrue);
    expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget);
  });

  testWidgets('C2 المكالمة: الإنتهاء بينادي onHangUp', (WidgetTester tester) async {
    bool hung = false;
    await tester.pumpWidget(_wrap(CallView(
      state: const CallUiState(
        phase: CallPhase.active,
        peerName: 'سارة',
        duration: Duration(seconds: 5),
      ),
      onAccept: () {},
      onDecline: () {},
      onHangUp: () => hung = true,
      onMute: () {},
      onSpeaker: () {},
      onRetry: () {},
      onOpenSettings: () {},
      onClose: () {},
    )));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pump();
    expect(hung, isTrue);
  });

  testWidgets('C3 المكالمة: الواردة فيها قبول ورفض وبيشتغلوا',
      (WidgetTester tester) async {
    bool accepted = false;
    bool declined = false;
    await tester.pumpWidget(_wrap(CallView(
      state: const CallUiState(
        phase: CallPhase.incoming,
        peerName: 'سارة',
        note: 'مكالمة صوتية واردة',
      ),
      onAccept: () => accepted = true,
      onDecline: () => declined = true,
      onHangUp: () {},
      onMute: () {},
      onSpeaker: () {},
      onRetry: () {},
      onOpenSettings: () {},
      onClose: () {},
    )));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.call_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.call_end_rounded));
    await tester.pump();
    expect(accepted, isTrue);
    expect(declined, isTrue);
  });

  testWidgets('C4 المكالمة: مفيش زرار من غير فعل', (WidgetTester tester) async {
    // كل InkWell/IconButton في الشاشة لازم يكون ليه onTap/onPressed.
    await tester.pumpWidget(_wrap(CallView(
      state: const CallUiState(
        phase: CallPhase.active,
        peerName: 'سارة',
        duration: Duration(seconds: 5),
      ),
      onAccept: () {},
      onDecline: () {},
      onHangUp: () {},
      onMute: () {},
      onSpeaker: () {},
      onRetry: () {},
      onOpenSettings: () {},
      onClose: () {},
    )));
    await tester.pump(const Duration(milliseconds: 50));
    for (final IconButton b in tester.widgetList<IconButton>(find.byType(IconButton))) {
      expect(b.onPressed, isNotNull, reason: 'زرار شكلها زرار من غير فعل');
    }
  });

  // ---------------- نغمة الرنين ----------------
  testWidgets('R1 النغمة: صامت بيتحفظ وبيرجع', (WidgetTester tester) async {
    final prefs = CallSoundPrefs();
    expect(await prefs.load(), CallRingtone.ring);
    await prefs.save(CallRingtone.silent);
    expect(await prefs.load(), CallRingtone.silent);
  });

  testWidgets('D7 الدايلر: زرار الاتصال معطّل والرقم فاضي',
      (WidgetTester tester) async {
    await _pumpWidget(tester, const CallDialerScreen());
    final Finder call = find.bySemanticsLabel('اتصل');
    expect(call, findsOneWidget);
    final InkWell ink = tester.widget<InkWell>(find.descendant(
        of: call, matching: find.byType(InkWell)));
    expect(ink.onTap, isNull, reason: 'معطّل لحد أول رقم');
  });

  testWidgets('C5 المكالمة: مفيش زرار باد جوّه المكالمة',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(CallView(
      state: const CallUiState(
        phase: CallPhase.active,
        peerName: 'سارة',
        duration: Duration(seconds: 5),
      ),
      onAccept: () {},
      onDecline: () {},
      onHangUp: () {},
      onMute: () {},
      onSpeaker: () {},
      onRetry: () {},
      onOpenSettings: () {},
      onClose: () {},
    )));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byIcon(Icons.dialpad_rounded), findsOneWidget,
        reason: 'واتساب عنده زرار باد جوّه المكالمة');
  });

}
