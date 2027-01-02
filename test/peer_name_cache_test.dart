// كاش أسماء المتصلين: الاسم يظهر من أول لحظة بدل ما يستنى البروفايل.
//
// الخلفية المقاسة: حدث المكالمة مش بيحمل اسم، و`profiles_public` بترجع بعد
// ١٨٨–٥٨٠ مللي (وسط ~٤٩٠) على الباك اند الحقيقي. في النافذة دي الشاشة كانت
// بتقول «مكالمة صوتية» والإشعار «مكالمة جارية».
//
// flutter test test/peer_name_cache_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:messenger/core/settings/notification_alerts.dart';
import 'package:messenger/data/peer_name_cache.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_service.dart';

CallSession _call() => CallSession(
      id: 'call-1',
      chatId: 'chat-1',
      callerId: 'u-caller',
      calleeId: 'u-me',
      status: CallStatus.ringing,
      startedAt: DateTime.now(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // نغمة الرنين بتستخدم just_audio، ومفيش بلجن في التست: من غير الموك ده
  // كل `start/stop` بيرمي MissingPluginException في الـzone ويفشّل تست
  // مالهوش علاقة بالصوت.
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.ryanheise.just_audio.methods'),
      (MethodCall call) async => null,
    );
  });

  // CallService بياخد معرّف المستخدم من `Supabase.instance`، فلازم يتهيأ.
  // عنوان وهمي: التست ده مابيلمسش شبكة، وأي نداء شبكة جوه المكالمة بيفشل
  // وبيتبلع (نفس اللي بيحصل على منصة مش مدعومة).
  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await Supabase.initialize(
      url: 'https://test.invalid',
      // ignore: deprecated_member_use
      anonKey: 'test-key',
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PeerNameCache.instance.resetForTest();
    // «صامت» للمكالمات: من غير كده CallRinger بيفتح just_audio، ومفيش بلجن
    // في التست، فبيطلع خطأ غير ملتقط من جوه المكتبة نفسها ويفشّل التست
    // بخطأ مالوش علاقة بالاسم.
    NotificationAlertStore.instance.reset();
    NotificationAlertStore.instance.of(NotificationKind.call).value =
        NotificationAlert.silent;
    // الخدمة كائن واحد للتطبيق كله: حالة تست بتتسرّب للي بعده.
    CallService.instance.debugSetState(const CallUiState(phase: CallPhase.ended));
    CallService.instance.acknowledgeEnded();
  });

  group('الكاش', () {
    test('بيحفظ الاسم ويقراه بعد إعادة التحميل من التخزين', () async {
      await PeerNameCache.instance.remember(<String, String>{'u-1': 'سارة'});
      // عملية جديدة: الكاش في الذاكرة بيتصفّر، والقراءة من التخزين.
      PeerNameCache.instance.resetForTest();
      await PeerNameCache.instance.load();
      expect(PeerNameCache.instance.nameFor('u-1'), 'سارة');
    });

    test('الاسم الفاضي ما بيتخزنش، والاسم اللي مش موجود بيرجع فاضي', () async {
      await PeerNameCache.instance.remember(<String, String>{
        'u-1': '   ',
        'u-2': 'سارة',
      });
      expect(PeerNameCache.instance.nameFor('u-1'), '');
      expect(PeerNameCache.instance.nameFor('u-9'), '');
      expect(PeerNameCache.instance.length, 1);
    });

    test('السقف: الأقدم بيتشال والأحدث بيفضل', () async {
      final Map<String, String> many = <String, String>{};
      for (int i = 0; i < PeerNameCache.maxEntries + 5; i++) {
        many['u-$i'] = 'اسم $i';
      }
      await PeerNameCache.instance.remember(many);
      expect(PeerNameCache.instance.length, PeerNameCache.maxEntries);
      expect(PeerNameCache.instance.nameFor('u-0'), '');
      expect(
        PeerNameCache.instance.nameFor('u-${PeerNameCache.maxEntries + 4}'),
        'اسم ${PeerNameCache.maxEntries + 4}',
      );
    });

    test('تخزين تالف ما بيكسرش التحميل', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        PeerNameCache.storageKey: 'مش JSON',
      });
      PeerNameCache.instance.resetForTest();
      await PeerNameCache.instance.load();
      expect(PeerNameCache.instance.nameFor('u-1'), '');
    });
  });

  group('اسم المتصل النهائي', () {
    test('الحمولة أولى لو فيها اسم', () async {
      await PeerNameCache.instance.remember(<String, String>{'u-1': 'من الكاش'});
      expect(
        PeerNameCache.resolveCallerName(fromPayload: 'من الحمولة', callerId: 'u-1'),
        'من الحمولة',
      );
    });

    test('الحمولة فاضية: الاسم من الكاش', () async {
      await PeerNameCache.instance.remember(<String, String>{'u-1': 'من الكاش'});
      expect(
        PeerNameCache.resolveCallerName(fromPayload: '  ', callerId: 'u-1'),
        'من الكاش',
      );
    });

    test('مفيش حمولة ولا كاش: فاضي (السلوك القديم، مفيش انتظار)', () {
      expect(
        PeerNameCache.resolveCallerName(fromPayload: '', callerId: 'u-9'),
        '',
      );
    });
  });

  group('المكالمة الواردة', () {
    test('الحالة بتبدأ بالاسم من الكاش من غير أي شبكة', () async {
      await PeerNameCache.instance.remember(<String, String>{'u-caller': 'سارة'});
      await CallService.instance.handleIncoming(_call());
      expect(CallService.instance.state.peerName, 'سارة');
      expect(CallService.instance.state.phase, CallPhase.incoming);
    });

    test('من غير كاش: الاسم فاضي زي الأول', () async {
      await CallService.instance.handleIncoming(_call());
      expect(CallService.instance.state.peerName, '');
    });
  });

  group('تخزين الأسماء وقت قراءتها', () {
    /// الحراسة على المصدر: `namesFor` هي المكان الوحيد اللي بيقرا أسماء
    /// الناس أصلًا، فلازم هي اللي تغذّي الكاش. لو السطر ده اتشال، الكاش
    /// بيفضل فاضي والمكالمة ترجع تستنى ~٥٠٠ مللي من غير ما تست عيّط.
    test('namesFor بيحفظ الأسماء في الكاش', () {
      final String source =
          File('lib/features/calls/call_repository.dart').readAsStringSync();
      final int start = source.indexOf('Future<Map<String, String>> namesFor');
      expect(start, greaterThan(-1));
      final int end = source.indexOf('/// إحصاءات الاتصال', start);
      final String body = source.substring(start, end > start ? end : source.length);
      expect(body, contains('PeerNameCache.instance.remember'));
    });
  });

  group('معالج البوش', () {
    /// الحراسة على المصدر: المسار الخلفي لازم يمر على `resolveCallerName`.
    /// لو رجع ياخد `caller_name` الخام، الاسم بيرجع «مستخدم» لما الحمولة
    /// تيجي فاضية، والـisolate مالوش جلسة يستعلم بيها.
    test('بيستخدم resolveCallerName مش الحمولة الخام', () {
      final String source =
          File('lib/data/push_service.dart').readAsStringSync();
      final int start = source.indexOf('firebaseBackgroundHandler');
      expect(start, greaterThan(-1));
      final String body = source.substring(start);
      final int incoming = body.indexOf("type'] == 'incoming_call'");
      expect(incoming, greaterThan(-1));
      final int end =
          incoming + 1200 < body.length ? incoming + 1200 : body.length;
      final String block = body.substring(incoming, end);
      expect(block, contains('PeerNameCache.resolveCallerName'));
      expect(block, contains('PeerNameCache.instance.load()'));
    });
  });
}
