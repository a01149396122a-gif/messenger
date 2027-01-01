import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/native_notification_bridge.dart';
import 'package:messenger/data/notifications/notification_presenter.dart';
import 'package:messenger/data/notifications/notification_presenter_selector.dart';

/// اختيار الباك-إند: التحويل الأولي للمسار الأصلي + الرجوع التلقائي.
///
/// العيب اللي الاختبارات دي بتحرسه: الراية (`notif_backend`) كانت مالهاش
/// كاتب خالص — الجسر الأصلي مبني وشغال ومحدش بيحوّل عليه، فكل إشعار كان
/// لسه بيتعرض من flutter_local_notifications على `messages_channel_v2`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel bridgeChannel =
      MethodChannel(NativeNotificationBridge.channelName);

  final List<MethodCall> bridgeCalls = <MethodCall>[];
  String backend = 'legacy';
  bool hasChoice = false;
  bool saveSucceeds = true;

  setUp(() {
    bridgeCalls.clear();
    backend = 'legacy';
    hasChoice = false;
    saveSucceeds = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, (MethodCall call) async {
      bridgeCalls.add(call);
      switch (call.method) {
        case 'getNotificationBackend':
          return backend;
        case 'hasNotificationBackendChoice':
          return hasChoice;
        case 'setNotificationBackend':
          if (!saveSucceeds) return false;
          backend = (call.arguments as Map<Object?, Object?>)['backend'] as String;
          hasChoice = true;
          return true;
        default:
          return true;
      }
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(bridgeChannel, null);
  });

  List<String?> savedBackends() => bridgeCalls
      .where((MethodCall c) => c.method == 'setNotificationBackend')
      .map((MethodCall c) => (c.arguments as Map<Object?, Object?>)['backend'] as String?)
      .toList(growable: false);

  NotificationPresenterSelector selector({
    required List<PresentOutcome> nativeOutcomes,
    FakePresenter? legacy,
  }) {
    return NotificationPresenterSelector(
      native: FakePresenter(NotificationBackend.native, nativeOutcomes),
      legacy: legacy ?? FakePresenter(NotificationBackend.legacy, <PresentOutcome>[]),
      bridge: NativeNotificationBridge(),
    );
  }

  MessageNotificationPayload message(String id) => MessageNotificationPayload(
        chatId: 'chat-1',
        messageId: id,
        senderName: 'نور',
        chatTitle: 'نور',
        body: 'إزيك',
        isGroup: false,
        playSound: true,
        vibrate: true,
        timestampMs: 1700000000000,
      );

  test('تنصيب لسه ماخترش: بيتحوّل للأصلي مرة واحدة', () async {
    final NotificationPresenterSelector s = selector(nativeOutcomes: <PresentOutcome>[]);

    expect(await s.adoptNativeOnce(), isTrue);
    expect(savedBackends(), <String>['native']);
    expect(backend, 'native');
  });

  test('تنصيب اختار قبل كده: التحويل مابيلمسش الراية', () async {
    hasChoice = true;
    backend = 'legacy';
    final NotificationPresenterSelector s = selector(nativeOutcomes: <PresentOutcome>[]);

    expect(await s.adoptNativeOnce(), isFalse);
    expect(savedBackends(), isEmpty, reason: 'الاختيار المحفوظ مبيتكتبش فوقه');
  });

  test('فشلين من غير عرض ورا بعض: رجوع تلقائي للمكتبة', () async {
    backend = 'native';
    hasChoice = true;
    final FakePresenter legacy = FakePresenter(NotificationBackend.legacy, <PresentOutcome>[]);
    final NotificationPresenterSelector s = selector(
      nativeOutcomes: <PresentOutcome>[
        const PresentOutcome(PresentOutcomeKind.failedNoDisplay, reason: 'no_permission'),
        const PresentOutcome(PresentOutcomeKind.failedNoDisplay, reason: 'no_permission'),
      ],
      legacy: legacy,
    );

    await s.presentMessage(message('m1'));
    expect(savedBackends(), isEmpty, reason: 'فشل واحد مش دليل');
    await s.presentMessage(message('m2'));

    expect(savedBackends(), <String>['legacy']);
    expect(backend, 'legacy');
    expect(legacy.calls, 2, reason: 'المستخدم شاف الإشعارين من المكتبة');
  });

  test('عرض ناجح بين الفشلين بيصفّر العدّاد', () async {
    backend = 'native';
    hasChoice = true;
    final NotificationPresenterSelector s = selector(
      nativeOutcomes: <PresentOutcome>[
        const PresentOutcome(PresentOutcomeKind.failedNoDisplay, reason: 'once'),
        const PresentOutcome(PresentOutcomeKind.posted),
        const PresentOutcome(PresentOutcomeKind.failedNoDisplay, reason: 'once'),
      ],
    );

    await s.presentMessage(message('m1'));
    await s.presentMessage(message('m2'));
    await s.presentMessage(message('m3'));

    expect(savedBackends(), isEmpty);
  });

  test('رد ضايع مرتين: مفيش رجوع للمكتبة في الرسالة نفسها، بس الراية بترجع',
      () async {
    backend = 'native';
    hasChoice = true;
    final FakePresenter legacy = FakePresenter(NotificationBackend.legacy, <PresentOutcome>[]);
    final NotificationPresenterSelector s = selector(
      nativeOutcomes: <PresentOutcome>[
        const PresentOutcome(PresentOutcomeKind.failedAmbiguous, reason: 'ipc_timeout'),
        const PresentOutcome(PresentOutcomeKind.failedAmbiguous, reason: 'ipc_timeout'),
      ],
      legacy: legacy,
    );

    await s.presentMessage(message('m1'));
    await s.presentMessage(message('m2'));

    expect(legacy.calls, 0, reason: 'الجسر ممكن يكون عرض: الرجوع بيعمل إشعارين');
    expect(savedBackends(), <String>['legacy'], reason: 'الرسايل الجاية من المكتبة');
  });

  test('المعاينة مابتحسبش في الرجوع', () async {
    backend = 'native';
    hasChoice = true;
    final NotificationPresenterSelector s = selector(
      nativeOutcomes: <PresentOutcome>[
        const PresentOutcome(PresentOutcomeKind.failedNoDisplay, reason: 'preview'),
        const PresentOutcome(PresentOutcomeKind.failedNoDisplay, reason: 'preview'),
      ],
    );

    await s.presentMessage(message('preview-1'), countFailures: false);
    await s.presentMessage(message('preview-2'), countFailures: false);

    expect(savedBackends(), isEmpty);
  });

  test('الراية legacy: الجسر الأصلي ماتناداش', () async {
    backend = 'legacy';
    hasChoice = true;
    final FakePresenter native = FakePresenter(NotificationBackend.native, <PresentOutcome>[]);
    final NotificationPresenterSelector s = NotificationPresenterSelector(
      native: native,
      legacy: FakePresenter(NotificationBackend.legacy, <PresentOutcome>[]),
      bridge: NativeNotificationBridge(),
    );

    await s.presentMessage(message('m1'));
    expect(native.calls, 0);
  });
}

final class FakePresenter implements NotificationPresenter {
  FakePresenter(this.backend, this.outcomes);

  @override
  final NotificationBackend backend;

  final List<PresentOutcome> outcomes;
  int calls = 0;

  @override
  Future<PresentOutcome> showMessage(MessageNotificationPayload payload) async {
    calls++;
    if (outcomes.isEmpty) return const PresentOutcome(PresentOutcomeKind.posted);
    return outcomes.removeAt(0);
  }

  @override
  Future<PresentOutcome> showDigest(DigestSummaryPayload payload) async =>
      const PresentOutcome(PresentOutcomeKind.posted);

  @override
  Future<void> cancelChat(String chatId) async {}

  @override
  Future<void> revokeMessage({required String chatId, required String messageId}) async {}
}
