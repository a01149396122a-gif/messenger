import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_network.dart';
import 'package:messenger/features/calls/call_service.dart';

/// حراس دورة حياة المكالمة: تسريب الاتصال والمايك، إشارات بتضيع، مكالمة
/// بتفضل معلّقة، وإعادة اتصال بعد فشل ICE.
CallSignalRow signalRow(
  int id, {
  String from = 'peer-a',
  String kind = 'ice',
}) {
  return CallSignalRow(
    id: id,
    callId: 'call-1',
    fromUser: from,
    kind: kind,
    payload: const <String, dynamic>{},
    createdAt: DateTime(2026, 12, 23),
  );
}

void main() {
  group('إشارات call_signals بتتفوت', () {
    test('بتتطبق بالترتيب والمؤشر بيقف عند آخر واحدة اتطبقت', () async {
      final applied = <int>[];
      final cursor = await applySignalsInOrder(
        rows: <CallSignalRow>[signalRow(1), signalRow(2), signalRow(3)],
        cursor: 0,
        myUid: 'me',
        applied: <int>{},
        apply: (row) async => applied.add(row.id),
      );
      expect(applied, <int>[1, 2, 3]);
      expect(cursor, 3);
    });

    test('إشارة فشلت: المؤشر ما يتخطاهاش واللي بعدها ما يتطبقش', () async {
      // العيب اللي التست ده بيقفله: المؤشر كان بيتقدم قبل التطبيق، فإشارة
      // واحدة فشلت كانت بتتخطى هي وكل اللي بعدها — الـoffer/الـanswer
      // يضيعوا والمكالمة تفضل «بيتوصل…» للأبد.
      final applied = <int>[];
      final cursor = await applySignalsInOrder(
        rows: <CallSignalRow>[signalRow(1), signalRow(2), signalRow(3)],
        cursor: 0,
        myUid: 'me',
        applied: <int>{},
        apply: (row) async {
          if (row.id == 2) throw StateError('setRemoteDescription failed');
          applied.add(row.id);
        },
      );
      expect(applied, <int>[1]);
      expect(cursor, 1);

      // المحاولة الجاية بتقرا من نفس المكان وبتكمّل من الإشارة اللي فشلت.
      final retried = <int>[];
      final next = await applySignalsInOrder(
        rows: <CallSignalRow>[signalRow(1), signalRow(2), signalRow(3)],
        cursor: cursor,
        myUid: 'me',
        applied: <int>{},
        apply: (row) async => retried.add(row.id),
      );
      expect(retried, <int>[2, 3]);
      expect(next, 3);
    });

    test('إشارتنا إحنا بتتخطى بس المؤشر بيعديها', () async {
      final applied = <int>[];
      final cursor = await applySignalsInOrder(
        rows: <CallSignalRow>[
          signalRow(4, from: 'me'),
          signalRow(5, from: 'peer-a'),
        ],
        cursor: 3,
        myUid: 'me',
        applied: <int>{},
        apply: (row) async => applied.add(row.id),
      );
      expect(applied, <int>[5]);
      expect(cursor, 5);
    });

    test('إشارة اتطبقت من البث ما بتتطبقش تاني', () async {
      final applied = <int>[];
      final seen = <int>{7};
      final cursor = await applySignalsInOrder(
        rows: <CallSignalRow>[signalRow(7), signalRow(8)],
        cursor: 6,
        myUid: 'me',
        applied: seen,
        apply: (row) async => applied.add(row.id),
      );
      expect(applied, <int>[8]);
      expect(cursor, 8);
      // اللي اتطبقت خلاص اتشالت من القايمة، فمابتنموش بلا نهاية.
      expect(seen, isEmpty);
    });

    test('القراءة بتبدأ بعد آخر إشارة اتشافت', () {
      final rows = <CallSignalRow>[signalRow(9), signalRow(10)];
      expect(
        pendingSignals(rows: rows, afterId: 9, applied: <int>{})
            .map((row) => row.id)
            .toList(),
        <int>[10],
      );
    });
  });

  group('إنهاء مكالمة جديدة وقت إنهاء مكالمة قديمة', () {
    test('مكالمة تانية بتتقفل عادي والقديمة لسه بتكتب في الخلفية', () {
      // الإلغاء بقى متفائل: الشاشة بتقفل فورًا والطلب بيكمّل لحد ١٦ ثانية.
      // علم واحد لكل المكالمات كان بيخلّي إنهاء المكالمة الجديدة يرجّع من
      // غير ما يقفلها: الصف يفضل مفتوح والشاشة «منتهية» والمايك شغال.
      final guard = CallEndGuard();
      expect(guard.begin('call-old'), isTrue);
      expect(guard.isEnding('call-old'), isTrue);

      // مكالمة جديدة ليها مفتاحها هي.
      expect(guard.isEnding('call-new'), isFalse);
      expect(guard.begin('call-new'), isTrue);
      expect(guard.isEnding('call-new'), isTrue);
    });

    test('نفس المكالمة ما بتتقفلش مرتين', () {
      final guard = CallEndGuard();
      expect(guard.begin('call-1'), isTrue);
      expect(guard.begin('call-1'), isFalse);
    });

    test('إنهاء قديم ما بيمسحش إنهاء شغال', () {
      final guard = CallEndGuard();
      guard.begin('call-old');
      guard.begin('call-new');
      guard.release('call-old');
      expect(guard.isEnding('call-new'), isTrue);
      guard.release('call-new');
      expect(guard.isEnding('call-new'), isFalse);
    });
  });

  group('المكالمة قفلت وإحنا بنجهّز الميديا', () {
    test('مكالمة انتهت: الإعداد يتوقف واللي اتفتح بيتقفل', () {
      expect(
        setupAbandoned(
          phase: CallPhase.ended,
          setupCallId: 'call-1',
          currentCallId: 'call-1',
        ),
        isTrue,
      );
      expect(
        setupAbandoned(
          phase: CallPhase.idle,
          setupCallId: 'call-1',
          currentCallId: 'call-1',
        ),
        isTrue,
      );
    });

    test('مكالمة تانية بدأت: إعداد المكالمة القديمة يتوقف', () {
      expect(
        setupAbandoned(
          phase: CallPhase.outgoing,
          setupCallId: 'call-1',
          currentCallId: 'call-2',
        ),
        isTrue,
      );
      expect(
        setupAbandoned(
          phase: CallPhase.outgoing,
          setupCallId: 'call-1',
          currentCallId: null,
        ),
        isTrue,
      );
    });

    test('نفس المكالمة لسه شغالة: الإعداد بيكمّل', () {
      expect(
        setupAbandoned(
          phase: CallPhase.connecting,
          setupCallId: 'call-1',
          currentCallId: 'call-1',
        ),
        isFalse,
      );
    });
  });

  group('إعادة الاتصال بعد فشل ICE', () {
    test('المتصل بيبعت offer جديد بعد restartIce', () {
      // من غير الـoffer المرشحين الجداد محدش بياخدهم والاتصال ما بيرجعش.
      expect(
        shouldSendIceRestartOffer(isCaller: true, callOpen: true),
        isTrue,
      );
    });

    test('المستقبل ما يبعتش: الاتنين مع بعض = glare', () {
      expect(
        shouldSendIceRestartOffer(isCaller: false, callOpen: true),
        isFalse,
      );
    });

    test('مكالمة اتقفلت: مفيش إعادة تفاوض', () {
      expect(
        shouldSendIceRestartOffer(isCaller: true, callOpen: false),
        isFalse,
      );
    });

    test('محاولة واحدة بس وبعدها رسالة واضحة', () {
      expect(shouldRetryIce(attempts: 0, maxAttempts: 1, callStillOpen: true),
          isTrue);
      expect(shouldRetryIce(attempts: 1, maxAttempts: 1, callStillOpen: true),
          isFalse);
      expect(shouldRetryIce(attempts: 0, maxAttempts: 1, callStillOpen: false),
          isFalse);
    });
  });

  group('مهلة الرنين عند المستقبل', () {
    final started = DateTime(2026, 12, 26, 12, 0, 0);
    CallSession session({DateTime? expiresAt}) => CallSession(
          id: 'c1',
          chatId: 'chat-1',
          callerId: 'a',
          calleeId: 'b',
          status: CallStatus.ringing,
          startedAt: started,
          expiresAt: expiresAt,
        );

    test('المهلة من الصف: expires_at لو موجود', () {
      // عرض اتأخر (بوش اتأخر أو قراءة بعد انقطاع) لازم يرن الوقت الباقي بس،
      // مش ٤٥ ثانية جديدة من لحظة وصوله.
      final deadline = ringDeadlineFor(
        session(expiresAt: started.add(const Duration(seconds: 20))),
      );
      expect(deadline, started.add(const Duration(seconds: 20)));
    });

    test('مفيش expires_at: started_at + المهلة المحلية', () {
      expect(ringDeadlineFor(session()), started.add(CallService.ringTimeout));
    });

    test('الوقت خلص لما اللحظة تساوي المهلة أو تعديها', () {
      final deadline = started.add(CallService.ringTimeout);
      expect(ringExpired(deadline, deadline), isTrue);
      expect(
        ringExpired(deadline, deadline.subtract(const Duration(seconds: 1))),
        isFalse,
      );
    });
  });

  group('نهاية المكالمة من ناحية المستقبل', () {
    String status({
      required String local,
      required bool answered,
      required bool callee,
      CallPhase phase = CallPhase.incoming,
    }) =>
        endStatusForSide(
          status: local,
          answered: answered,
          iAmCallee: callee,
          phase: phase,
        );

    test('مستقبل ما ردّش: «انتهت» بتتكتب «فائتة»', () {
      // الصف اللي بيتقفل من مسار تاني (كنس السيرفر/شاشة النظام) كان بيوصل
      // للسجل «مكالمة واردة» بمدة، والمستخدم ما ردّش عليها أصلًا.
      expect(
        status(local: 'ended', answered: false, callee: true),
        'missed',
      );
    });

    test('مستقبل رد فعلًا: «انتهت» زي ما هي', () {
      expect(status(local: 'ended', answered: true, callee: true), 'ended');
    });

    test('المتصل: مفيش تصحيح (إلغاء المتصل مش فائتة عنده)', () {
      expect(status(local: 'ended', answered: false, callee: false), 'ended');
    });

    test('حالات تانية مابتتغيرش', () {
      expect(status(local: 'declined', answered: false, callee: true),
          'declined');
      expect(status(local: 'failed', answered: false, callee: true), 'failed');
      expect(
        status(
          local: 'ended',
          answered: false,
          callee: true,
          phase: CallPhase.connecting,
        ),
        'ended',
      );
    });
  });

  group('مدة المكالمة اللي بتتسجل', () {
    final answered = DateTime(2026, 12, 26, 12, 0, 0);

    test('من answered_at لآخر لحظة، مش من عدّاد الواجهة', () {
      // العدّاد بيبدأ مع اتصال الميديا، فكان بيسجل مدة أقصر من الحقيقية
      // (٤ ثواني) بينما الفرق بين answered_at و ended_at ٦ ثواني.
      final duration = callDurationFor(
        answeredAt: answered,
        endedAt: answered.add(const Duration(seconds: 6)),
        ticked: const Duration(seconds: 4),
      );
      expect(duration, const Duration(seconds: 6));
    });

    test('مفيش answered_at: بنرجع لعدّاد الواجهة', () {
      expect(
        callDurationFor(
          answeredAt: null,
          endedAt: answered,
          ticked: const Duration(seconds: 4),
        ),
        const Duration(seconds: 4),
      );
    });

    test('ساعة الجهاز رجعت لورا: مدة سالبة بتتحول لصفر', () {
      expect(
        callDurationFor(
          answeredAt: answered,
          endedAt: answered.subtract(const Duration(seconds: 2)),
          ticked: Duration.zero,
        ),
        Duration.zero,
      );
    });
  });

  group('الكتم بعد إعادة محاولة المايك', () {
    test('مكتوم: التراك الجديد بيبدأ مقفول', () {
      // «جرّب المايك تاني» بيجيب تراك جديد. الكتم كان بيضيع معاه، فالمايك
      // يرجع شغال والزرار لسه «إلغاء الكتم».
      expect(audioTrackEnabledFor(muted: true), isFalse);
    });

    test('مش مكتوم: التراك شغال', () {
      expect(audioTrackEnabledFor(muted: false), isTrue);
    });
  });

  group('مكالمة واردة من الريل تايم والتطبيق في الخلفية', () {
    // العيب: مسار الريل تايم كان بيعرض شاشة جوه التطبيق بس، والسؤال على
    // الجدول موقوف في الخلفية. النتيجة مكالمة بتضيع من غير إشعار.
    test('في الخلفية: إشعار نظام لازم يظهر', () {
      expect(
        shouldShowSystemRing(foreground: false, callId: 'call-1'),
        isTrue,
      );
    });

    test('في المقدمة: مفيش إشعار نظام (الشاشة جوه التطبيق كفاية)', () {
      expect(
        shouldShowSystemRing(foreground: true, callId: 'call-1'),
        isFalse,
      );
    });

    test('نفس المكالمة اللي البوش عرضها: مفيش رنة تانية', () {
      expect(
        shouldShowSystemRing(
          foreground: false,
          callId: 'call-1',
          alreadyShownFor: 'call-1',
        ),
        isFalse,
      );
      // مكالمة تانية بعدها لازم تظهر عادي.
      expect(
        shouldShowSystemRing(
          foreground: false,
          callId: 'call-2',
          alreadyShownFor: 'call-1',
        ),
        isTrue,
      );
    });

    test('مكالمة من غير رقم: مفيش إشعار', () {
      expect(
        shouldShowSystemRing(foreground: false, callId: ''),
        isFalse,
      );
    });
  });
}
