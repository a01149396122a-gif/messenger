// تستات التأكيد للتلاتة اللي اتصلحوا في d1fd96af (٢٢ ديسمبر):
//   ١) الإلغاء بيقفل من أول ضغطة، مش بعد ما الشبكة ترد.
//   ٢) «بيرن…» مابيتقالش قبل ما جهاز المستلم يرن فعلًا.
//   ٣) اسم المتصل هو اسمه، مش اسم التطبيق.
//
// ليه الملف ده موجود: التغطية اللي كانت بتلمس التلاتة
// (test/audit/call_paths_behavior_test.dart) **بتطبع** PASS/FAIL من غير
// أي `expect`، فأي كسر في السلوك بكرة بيفضل «أخضر». هنا كل حالة ليها
// `expect` بيفشل لما السلوك يتكسر.
//
// اللي مش هنا: مكالمة حقيقية (WebRTC، مايك، سماعة، جهاز). مفيش جهاز ولا
// Android SDK في البيئة دي، والملف ده مابيدّعيش إنه بيغطيها.
//
// flutter test test/call_first_tap_ring_name_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_kit_service.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/theme/app_theme.dart';

CallUiState _state(CallPhase phase) => CallUiState(
      phase: phase,
      chatId: 'chat-1',
      peerId: 'u-2',
      peerName: 'سارة',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // لازم يتقفل قبل نهاية التست: `addTearDown` بيتنفّذ بعد تحقق الإطار،
  // فبيطلع «A SemanticsHandle was active at the end of the test».
  late SemanticsHandle semantics;
  setUp(() => semantics = TestWidgetsFlutterBinding.ensureInitialized()
      .ensureSemantics());
  tearDown(() => semantics.dispose());

  tearDown(() {
    // كل تست بيسيب الخدمة على مكالمة مفتوحة، واللي بعده بيبدأ من حالة
    // المكالمة دي. بنرجّعها idle من غير أي شبكة.
    CallService.instance.debugSetState(
      const CallUiState(phase: CallPhase.ended),
    );
    CallService.instance.acknowledgeEnded();
  });

  group('الإلغاء من أول ضغطة', () {
    test('hangUp بيحط ended وcloseNow قبل أي نداء شبكة', () async {
      CallService.instance.debugSetState(_state(CallPhase.outgoing));

      // مش بنستنى أي حاجة غير النداء نفسه: لو الإنهاء بقى بيستنى قراءة
      // الصف أو bye، الحالة هتفضل outgoing هنا والتست يفشل.
      await CallService.instance.hangUp();

      final CallUiState s = CallService.instance.state;
      expect(s.phase, CallPhase.ended);
      expect(
        s.closeNow,
        isTrue,
        reason: 'closeNow هي اللي بتخلي الشاشة تقفل في نفس اللحظة '
            'بدل مهلة الثانيتين',
      );
      expect(s.note, 'اتلغت');
    });

    test('الضغطة التانية والإنهاء اللي لسه بيكتب ما بيمنعوش القفل', () async {
      CallService.instance.debugSetState(_state(CallPhase.outgoing));
      await CallService.instance.hangUp();
      // الحالة الأولى بقت ended. ضغطة تانية (أو إنهاء تاني) لازم تفضل
      // ended، مش ترجع لمرحلة سابقة.
      await CallService.instance.hangUp();
      expect(CallService.instance.state.phase, CallPhase.ended);
    });

    testWidgets('شاشة المكالمة بتقفل بعد ضغطة واحدة على «إلغاء»', (t) async {
      t.view.physicalSize = const Size(390 * 2, 844 * 2);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);

      CallService.instance.debugSetState(_state(CallPhase.outgoing));

      // الشاشة بتشيل نفسها بـpop، فلازم تكون فوق مسار تاني. من غير المسار
      // ده الـNavigator بيرمي `_history.isNotEmpty` وده عيب في التست مش في
      // التطبيق (التطبيق بيعرضها فوق المحادثة).
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CallScreen(),
                  ),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('افتح'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 120));
      expect(find.byType(CallScreen), findsOneWidget);

      final Finder cancel = find.bySemanticsLabel('إلغاء').evaluate().isNotEmpty
          ? find.bySemanticsLabel('إلغاء').first
          : find.text('إلغاء').first;
      await t.tap(cancel, warnIfMissed: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 120));

      expect(
        find.byType(CallScreen),
        findsNothing,
        reason: 'الشاشة لازم تقفل من الضغطة الأولى',
      );
      expect(CallService.instance.state.phase, CallPhase.idle);
    });
  });

  group('«بيرن…» بعد رنين جهاز المستلم بس', () {
    /// مفيش باب عام لدالة تطبيق الإشارة، فالحراسة هنا على المصدر: أي تعديل
    /// بيخلي «بيرن…» تظهر من غير ACK بيكسر التست ده. الحماية الحقيقية
    /// (رنين جهاز حقيقي) محتاجة جهاز.
    test('«بيرن…» مربوطة بـ_ringAcked، والـACK بيتحط من إشارة ringing بس',
        () {
      final List<String> lines =
          File('lib/features/calls/call_service.dart').readAsLinesSync();
      final String source = lines.join('\n');

      // ١) نص الحالة بيتقال من مكان واحد، ومربوط بالـACK.
      final String ringNoteLine =
          lines.firstWhere((String l) => l.contains('_ringNote =>'));
      expect(
        ringNoteLine,
        allOf(contains('_ringAcked'), contains('بيرن…'),
            contains('جاري الاتصال…')),
        reason: 'نص «بيرن…» لازم يبقى مشروط بالـACK',
      );

      // ٢) الـACK بيتحط في مكان واحد بس، وجوه فرع إشارة ringing.
      final List<int> ackWrites = <int>[
        for (int i = 0; i < lines.length; i++)
          if (lines[i].contains('_ringAcked = true')) i,
      ];
      expect(ackWrites.length, 1,
          reason: 'أكتر من مكان بيحط _ringAcked: واحد منهم ممكن يشتغل '
              'من غير رنين حقيقي');
      final int at = ackWrites.single;
      final String context =
          lines.sublist(at - 4 < 0 ? 0 : at - 4, at + 1).join('\n');
      expect(context, contains("'ringing'"),
          reason: 'الـACK لازم يتطبّق على إشارة ringing بس');

      // ٣) المستقبل هو اللي بيبعت الإشارة لما جهازه يرن.
      expect(source, contains("sendSignal(callId: call.id, kind: 'ringing')"),
          reason: 'من غير الإرسال ده المتصل هيفضل «جاري الاتصال…» للأبد');
    });

    test('قبل الـACK الشاشة بتقول «جاري الاتصال…» مش «بيرن…»', () {
      // الحالة اللي الخدمة بتبدأ بيها المكالمة الصادرة (من startCall).
      expect(defaultCallNote(CallPhase.outgoing), 'جاري الاتصال…');
      // والنص الجاي من الخدمة هو اللي بيظهر، مش نص من عند الشاشة.
      expect(
        callStatusText(phase: CallPhase.outgoing, note: ''),
        'جاري الاتصال…',
      );
      expect(
        callStatusText(phase: CallPhase.outgoing, note: 'بيرن…'),
        'بيرن…',
      );
    });
  });

  group('اسم المتصل', () {
    test('شاشة النظام بتاخد الاسم من الباكيت، مش اسم التطبيق', () {
      // الحمولة بتحط caller_name من السيرفر (profiles.display_name).
      final params = CallKitService.incomingParams(
        callId: 'call-1',
        chatId: 'chat-1',
        callerId: 'u-2',
        callerName: 'سارة',
      );
      expect(params.nameCaller, 'سارة');
      expect(params.nameCaller, isNot(equals(params.appName)),
          reason: 'اسم التطبيق عمره ما يبقى اسم المتصل');
      expect(params.extra?['call_id'], 'call-1');
      expect(params.extra?['chat_id'], 'chat-1');
      expect(params.extra?['caller_id'], 'u-2');
    });

    test('اسم فاضي بيبقى «مستخدم» مش اسم التطبيق', () {
      final params = CallKitService.incomingParams(
        callId: 'call-1',
        chatId: 'chat-1',
        callerId: 'u-2',
        callerName: '',
      );
      expect(params.nameCaller, 'مستخدم');
      expect(params.nameCaller, isNot(equals(params.appName)));
    });

    testWidgets('شاشة المكالمة الواردة بتعرض اسم المتصل زي ما الخدمة بعتته',
        (t) async {
      CallService.instance.debugSetState(_state(CallPhase.incoming));
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const CallScreen(),
      ));
      await t.pump(const Duration(milliseconds: 60));

      expect(find.text('سارة'), findsWidgets);
      expect(find.text('التطبيق'), findsNothing);
      expect(find.text('رسايل'), findsNothing);
    });

    /// إشعار المكالمة الجارية (الخدمة الأمامية) هو اللي كان بيقول
    /// «التطبيق شغّال عشان المكالمة متقطعش»، والمستخدم قراها اسم المتصل.
    /// الكود ده Kotlin ومش بيتنفّذ هنا، فالحراسة على المصدر: العنوان لازم
    /// يبقى فيه اسم الطرف التاني، وممنوع النص القديم يرجع.
    test('إشعار الخدمة الأمامية بيعرض اسم الطرف التاني', () {
      final String kt = File(
        'android/app/src/main/kotlin/com/abdullah/messenger/'
        'CallForegroundService.kt',
      )
          .readAsLinesSync()
          // الكومنتات فيها النص القديم كمثال على العيب، فبنفحص الكود بس.
          .where((String l) => !l.trimLeft().startsWith('//'))
          .where((String l) => !l.trimLeft().startsWith('*'))
          .join('\n');
      expect(kt.contains(r'"مكالمة مع $peerName"'), isTrue,
          reason: 'العنوان لازم يكون اسم الطرف التاني');
      expect(kt.contains('التطبيق شغّال'), isFalse,
          reason: 'النص ده هو اللي المستخدم قراه اسم متصل');
      expect(kt.contains('setContentTitle("مكالمة جارية")'), isFalse,
          reason: 'عنوان ثابت من غير اسم بيخلي «التطبيق» يبان اسم متصل');
    });
  });
}
