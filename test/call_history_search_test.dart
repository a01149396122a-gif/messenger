// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// البحث في سجل المكالمات: خانة في الهيدر بتلاقي بالاسم أو بالمعرّف،
/// وبتكمّل صفحات أقدم بسقفين.
///
/// التستات هنا بتعدّ **الطلبات والـoffsets** اللي الـrepository اتسألها،
/// مش الصفوف الظاهرة بس: صفوف صح ممكن تطلع من ترقيم غلط.
///
/// بيانات صناعية محلية بس: repository وهمي بيرجّع صفحات زي السيرفر
/// بالظبط، وبيسمح بتعليق الرد (hold) عشان نجرب طلب لسه في الطريق.

const Map<String, String> _names = <String, String>{
  'uid-sara': 'سارة',
  'uid-mona': 'منى',
  'uid-karim': 'كريم',
};

final DateTime _now = DateTime(2026, 12, 28, 20, 0);

CallSession _call(String id, String peer, DateTime at, {bool outgoing = true}) =>
    CallSession(
      id: id,
      chatId: 'chat-$peer',
      callerId: outgoing ? 'me' : peer,
      calleeId: outgoing ? peer : 'me',
      status: CallStatus.ended,
      startedAt: at,
    );

List<CallSession> _page(int count, String peer, {int from = 0}) => <CallSession>[
      for (int i = 0; i < count; i++)
        _call('c${from + i}', peer, _now.subtract(Duration(minutes: from + i + 1))),
    ];

/// سجل بيحترم الصفحات، وبيسجّل كل offset اتطلب، وبيمنع/يسمح بالرد.
class _ControlledRepository extends CallRepository {
  _ControlledRepository(this.pages);

  /// صفحة لكل index؛ لو الـindex بره القايمة يبقى السجل خلص.
  final List<List<CallSession>> pages;

  /// كل offset اتطلب، بترتيب الطلب.
  final List<int> offsets = <int>[];

  /// أقصى عدد طلبات كانوا في الطريق في نفس اللحظة.
  int maxConcurrent = 0;
  int _concurrent = 0;

  Completer<void>? _gate;

  /// بيمسك كل طلب جديد لحد ما [release] تتنادى.
  void hold() => _gate = Completer<void>();

  void release() {
    final gate = _gate;
    _gate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
  }

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async {
    offsets.add(offset);
    _concurrent++;
    maxConcurrent = math.max(maxConcurrent, _concurrent);
    final gate = _gate;
    try {
      if (gate != null) await gate.future;
    } finally {
      _concurrent--;
    }
    final index = offset ~/ limit;
    if (index >= pages.length) return const <CallSession>[];
    return pages[index];
  }

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async => _names;
}

Future<void> _pump(WidgetTester tester, CallRepository repo) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: CallHistoryScreen(repository: repo),
  ));
  await tester.pumpAndSettle();
}

/// نص داخل صفوف القايمة بس: خانة البحث نفسها فيها نفس النص، فالبحث عن
/// `find.text` لوحده بيلاقي الاتنين.
Finder _rowText(String text) => find.descendant(
      of: find.byType(ListView),
      matching: find.text(text),
    );

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.byTooltip('بحث في المكالمات'));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField), query);
  await tester.pumpAndSettle();
}

Future<void> _closeSearch(WidgetTester tester) async {
  await tester.tap(find.byTooltip('إغلاق البحث'));
  await tester.pumpAndSettle();
}

void main() {
  // ── البحث نفسه ────────────────────────────────────────────────────────
  testWidgets('البحث بيتفتح من الهيدر وبيصفّي بالاسم',
      (WidgetTester tester) async {
    await _pump(
      tester,
      _ControlledRepository(<List<CallSession>>[
        <CallSession>[
          _call('1', 'uid-sara', _now.subtract(const Duration(minutes: 5))),
          _call('2', 'uid-mona', _now.subtract(const Duration(hours: 1))),
          _call('3', 'uid-karim', _now.subtract(const Duration(hours: 2))),
        ],
      ]),
    );

    expect(_rowText('سارة'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    await _openSearch(tester);
    await _type(tester, 'سارة');

    expect(find.byType(TextField), findsOneWidget);
    expect(_rowText('سارة'), findsOneWidget);
    expect(_rowText('منى'), findsNothing);
    expect(_rowText('كريم'), findsNothing);
  });

  testWidgets('البحث بيلاقي مكالمة أقدم من أول صفحة (٥٠)',
      (WidgetTester tester) async {
    // ٥٠ مكالمة في الصفحة الأولى، وكريم مكالمته رقم ٥٥.
    final repo = _ControlledRepository(<List<CallSession>>[
      <CallSession>[
        for (int i = 0; i < 50; i++)
          _call('a$i', i.isEven ? 'uid-sara' : 'uid-mona',
              _now.subtract(Duration(minutes: i + 1))),
      ],
      <CallSession>[
        for (int i = 0; i < 10; i++)
          _call('b$i', 'uid-karim', _now.subtract(Duration(days: 30 + i))),
      ],
    ]);
    await _pump(tester, repo);

    expect(repo.offsets, <int>[0]);
    expect(_rowText('كريم'), findsNothing);

    await _openSearch(tester);
    await _type(tester, 'كريم');

    expect(repo.offsets, contains(50), reason: 'البحث جاب الصفحة اللي بعدها');
    expect(_rowText('كريم'), findsWidgets);
    expect(_rowText('سارة'), findsNothing);
  });

  testWidgets('البحث بيشتغل بالمعرّف مش بالاسم بس',
      (WidgetTester tester) async {
    await _pump(
      tester,
      _ControlledRepository(<List<CallSession>>[
        <CallSession>[
          _call('1', 'uid-sara', _now.subtract(const Duration(minutes: 5))),
          _call('2', 'uid-mona', _now.subtract(const Duration(hours: 1))),
        ],
      ]),
    );

    await _openSearch(tester);
    await _type(tester, 'uid-mona');

    expect(_rowText('منى'), findsOneWidget);
    expect(_rowText('سارة'), findsNothing);
  });

  testWidgets('بحث من غير نتايج بيقول كده، ومسح البحث بيرجّع السجل كله',
      (WidgetTester tester) async {
    await _pump(
      tester,
      _ControlledRepository(<List<CallSession>>[
        <CallSession>[
          _call('1', 'uid-sara', _now.subtract(const Duration(minutes: 5))),
          _call('2', 'uid-mona', _now.subtract(const Duration(hours: 1))),
        ],
      ]),
    );

    await _openSearch(tester);
    await _type(tester, 'حد مش موجود خالص');
    expect(find.text('مفيش نتايج'), findsOneWidget);

    await tester.tap(find.text('مسح البحث'));
    await tester.pumpAndSettle();

    expect(find.text('مفيش نتايج'), findsNothing);
    expect(_rowText('سارة'), findsOneWidget);
    expect(_rowText('منى'), findsOneWidget);
  });

  testWidgets('قفل البحث بيرجّع السجل زي ما كان', (WidgetTester tester) async {
    await _pump(
      tester,
      _ControlledRepository(<List<CallSession>>[
        <CallSession>[
          _call('1', 'uid-sara', _now.subtract(const Duration(minutes: 5))),
          _call('2', 'uid-mona', _now.subtract(const Duration(hours: 1))),
        ],
      ]),
    );

    await _openSearch(tester);
    await _type(tester, 'سارة');
    expect(_rowText('منى'), findsNothing);

    await _closeSearch(tester);

    expect(find.byType(TextField), findsNothing);
    expect(_rowText('سارة'), findsOneWidget);
    expect(_rowText('منى'), findsOneWidget);
  });

  // ── الترقيم: سقف المرسل وسقف المقبول ──────────────────────────────────
  testWidgets('القفل وصفحة في الطريق: مفيش طلب جديد والقايمة زي ما كانت',
      (WidgetTester tester) async {
    final repo = _ControlledRepository(<List<CallSession>>[
      _page(50, 'uid-sara'),
      _page(50, 'uid-karim', from: 50),
      _page(50, 'uid-mona', from: 100),
    ]);
    await _pump(tester, repo);
    expect(repo.offsets, <int>[0]);

    repo.hold();
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'كريم');
    await tester.pump();
    expect(repo.offsets, <int>[0, 50], reason: 'الطلب في الطريق');

    await _closeSearch(tester);
    repo.release();
    await tester.pumpAndSettle();

    expect(repo.offsets, <int>[0, 50], reason: 'مفيش طلب جديد بعد القفل');
    expect(repo.maxConcurrent, 1, reason: 'طلب واحد في المرة');
    expect(_rowText('كريم'), findsNothing, reason: 'الصفحة القديمة ما اتطبقتش');
    expect(_rowText('سارة'), findsWidgets);
  });

  testWidgets('مسح النص وصفحة في الطريق: نفس الحكاية',
      (WidgetTester tester) async {
    final repo = _ControlledRepository(<List<CallSession>>[
      _page(50, 'uid-sara'),
      _page(50, 'uid-karim', from: 50),
    ]);
    await _pump(tester, repo);

    repo.hold();
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'كريم');
    await tester.pump();
    expect(repo.offsets, <int>[0, 50]);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    repo.release();
    await tester.pumpAndSettle();

    expect(repo.offsets, <int>[0, 50], reason: 'النص اتفضّى: مفيش طلب جديد');
    expect(_rowText('كريم'), findsNothing);
  });

  testWidgets('كتابة سريعة: سقف المقبول ١٠ صفحات وسقف المرسل ما بيتعداش',
      (WidgetTester tester) async {
    // ١٢ صفحة في السجل = ٦٠٠ مكالمة.
    final repo = _ControlledRepository(<List<CallSession>>[
      for (int i = 0; i < 12; i++) _page(50, i.isEven ? 'uid-sara' : 'uid-mon',
          from: i * 50),
    ]);
    await _pump(tester, repo);

    await _openSearch(tester);
    // أربع كتابات ورا بعض من غير انتظار بينهم.
    for (final String query in <String>['س', 'سا', 'سار', 'سارة']) {
      await tester.enterText(find.byType(TextField), query);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    // السقف المقبول: أول صفحة (من _load) + ٩ صفحات بحث = ١٠ صفحات = ٥٠٠ سجل.
    expect(repo.offsets.length, 10,
        reason: 'الطلبات: ${repo.offsets} — مفيش زيادة عن سقف المقبول');
    expect(repo.offsets, <int>[0, 50, 100, 150, 200, 250, 300, 350, 400, 450]);
    expect(repo.maxConcurrent, 1);

    // كتابة تانية بعد ما الميزانية خلصت: مفيش أي طلب جديد.
    await tester.enterText(find.byType(TextField), 'سار');
    await tester.pumpAndSettle();
    expect(repo.offsets.length, 10, reason: 'السقف مش بيترجع بالكتابة');
    expect(find.textContaining('مش داخلة في البحث'), findsOneWidget);
  });

  testWidgets('اقفل وافتح واكتب تاني: الميزانية فاضلة مصروفة',
      (WidgetTester tester) async {
    final repo = _ControlledRepository(<List<CallSession>>[
      for (int i = 0; i < 12; i++)
        _page(50, i.isEven ? 'uid-sara' : 'uid-mona', from: i * 50),
    ]);
    await _pump(tester, repo);

    await _openSearch(tester);
    await _type(tester, 'سارة');
    expect(repo.offsets.length, 10);
    await _closeSearch(tester);

    // إعادة فتح وكتابة من جديد: السقف عمر الشاشة، مش عمر البحث.
    await _openSearch(tester);
    await _type(tester, 'منى');
    expect(repo.offsets.length, 10,
        reason: 'القفل والفتح مابيرجّعوش الميزانية');
  });

  testWidgets('حلقة اقفل/افتح مع طلب في الطريق (٣ دورات)',
      (WidgetTester tester) async {
    final repo = _ControlledRepository(<List<CallSession>>[
      for (int i = 0; i < 12; i++) _page(50, 'uid-sara', from: i * 50),
    ]);
    await _pump(tester, repo);

    for (int cycle = 0; cycle < 3; cycle++) {
      repo.hold();
      await _openSearch(tester);
      await tester.enterText(find.byType(TextField), 'سارة');
      await tester.pump();
      await _closeSearch(tester);
      repo.release();
      await tester.pumpAndSettle();
    }

    // كل دورة أرسلت طلب واحد بس، ومفيش طلبين في الطريق مع بعض.
    expect(repo.offsets, <int>[0, 50, 50, 50],
        reason: '٣ إرسالات على نفس النطاق اللي ما اتحمّلش');
    expect(repo.maxConcurrent, 1);
    expect(repo.offsets.length - 1, 3, reason: 'سقف المرسل: ٣ من ٢٠');
  });

  testWidgets('صفحة قديمة اتشالت وبعدها إعادة محاولة: العدّادين مختلفين',
      (WidgetTester tester) async {
    // الصفحة التانية فيها صفّين كريم بس (عشان نعدّهم لو اتطبقت مرتين).
    final pageTwo = <CallSession>[
      _call('k1', 'uid-karim', _now.subtract(const Duration(days: 1))),
      _call('k2', 'uid-karim', _now.subtract(const Duration(days: 2))),
      for (int i = 0; i < 48; i++)
        _call('m$i', 'uid-mona', _now.subtract(Duration(days: 3 + i))),
    ];
    final repo = _ControlledRepository(<List<CallSession>>[
      _page(50, 'uid-sara'),
      pageTwo,
    ]);
    await _pump(tester, repo);

    repo.hold();
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'كريم');
    await tester.pump();
    expect(repo.offsets, <int>[0, 50], reason: 'الإرسال الأول');

    // جيل جديد قبل ما الرد يرجع: الكتابة اتغيّرت.
    await tester.enterText(find.byType(TextField), 'منى');
    await tester.pump();
    repo.release();
    await tester.pumpAndSettle();

    // إعادة محاولة لنفس الـoffset (النطاق لسه ما اتحمّلش) — إرسال تاني.
    // ٠ الصفحة الأولى، ٥٠ الإرسال اللي اتشال، ٥٠ إعادة المحاولة، وبعدها
    // ١٠٠ لأن السجل خلص (صفحة فاضية).
    expect(repo.offsets, <int>[0, 50, 50, 100],
        reason: 'إعادة محاولة تسلسلية، مش طلبين مع بعض');
    expect(repo.maxConcurrent, 1);

    // المقبول زاد مرة واحدة بس: صفوف كريم موجودة مرة واحدة. القايمة
    // بتبني الصفوف الظاهرة بس، فبننزل لحد صفوف كريم (تحت أول ٥٠) ونعدّهم.
    await _closeSearch(tester);
    for (int i = 0; i < 16 && find.text('كريم').evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    expect(find.text('كريم'), findsNWidgets(2),
        reason: 'الصفحة اتطبقت مرة واحدة بالظبط');
  });

  testWidgets('«عرض المزيد» أثناء تحميل البحث: مفيش offset مكرر ولا ناقص',
      (WidgetTester tester) async {
    final repo = _ControlledRepository(<List<CallSession>>[
      for (int i = 0; i < 5; i++) _page(50, 'uid-sara', from: i * 50),
    ]);
    await _pump(tester, repo);

    repo.hold();
    await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'سارة');
    await tester.pump();
    expect(repo.offsets, <int>[0, 50]);

    // «عرض المزيد» في نفس اللحظة: القفل المشترك بيمنع طلب تاني.
    final Finder more = find.text('عرض المزيد');
    if (more.evaluate().isNotEmpty) {
      await tester.tap(more, warnIfMissed: false);
      await tester.pump();
    }
    expect(repo.offsets, <int>[0, 50], reason: 'مفيش طلب متزامن');

    repo.release();
    await tester.pumpAndSettle();

    // الـoffsets تصاعدية بخطوة صفحة، مفيش مكرر ومفيش نطاق متخطّى.
    // ٥ صفحات (٠…٢٠٠) وطلب أخير على ٢٥٠ بيرجّع فاضي = نهاية السجل.
    expect(repo.offsets, <int>[0, 50, 100, 150, 200, 250]);
    expect(repo.offsets.toSet().length, repo.offsets.length);
  });

  testWidgets('سجل أقل من صفحة: مفيش طلب تاني خالص',
      (WidgetTester tester) async {
    final repo = _ControlledRepository(<List<CallSession>>[
      <CallSession>[
        _call('1', 'uid-sara', _now.subtract(const Duration(minutes: 5))),
        _call('2', 'uid-mona', _now.subtract(const Duration(hours: 1))),
        _call('3', 'uid-karim', _now.subtract(const Duration(hours: 2))),
      ],
    ]);
    await _pump(tester, repo);

    await _openSearch(tester);
    await _type(tester, 'سارة');

    expect(repo.offsets, <int>[0], reason: 'الصفحة الأولى هي السجل كله');
  });
}
