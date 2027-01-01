// عيب المستخدم على الويب: «مرفقات» → «المعرض» → إلغاء → الشريط السفلي بيموت.
//
// السبب: منتقي الملفات في المتصفح مش حوار في الشجرة — لو المستخدم قفله من
// غير اختيار، مفيش حدث `change` بيوصل والـFuture بيفضل معلّق للأبد. الحالة
// (`_picking`) بتفضل مرفوعة، والشات بيفضل مستني.
//
// القياس هنا مش نص الشاشة: بنعدّ **نداءات المنتقي**. لو الحالة اتقفلت،
// محاولة تانية بتفتح المنتقي تاني (نداء ٢). لو لسه معلّقة، النداء التاني
// بيترفض من غير ما يوصل للمنتقي (يفضل ١).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _Granted implements PermissionGateway {
  const _Granted();
  @override
  Future<PermissionState> status(AppPermission p) async => PermissionState.granted;
  @override
  Future<PermissionState> request(AppPermission p) async => PermissionState.granted;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openNotificationSettings() async {}
  @override
  Future<bool> openAutostartSettings() async => false;
  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;
  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => true;
  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late int pickerCalls;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugGalleryPicker = null;
    pickerCalls = 0;
  });
  tearDown(() => MediaService.debugGalleryPicker = null);

  Future<void> pumpChat(WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    // المنتقي فتح وقفل من غير نتيجة: الـFuture عمره ما بيحل.
    MediaService.debugGalleryPicker = () {
      pickerCalls++;
      return Completer<PickedMedia?>().future;
    };
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: ChatScreen(
          repository: repo,
          me: repo.me,
          chat: directChat(),
          permissionService: PermissionService(gateway: const _Granted()),
        ),
      ),
    ));
    await _settle(tester);
  }

  Future<void> openGallery(WidgetTester tester) async {
    await tester.tap(find.byTooltip('مرفقات').first);
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.photo_library_rounded).first);
    await _settle(tester);
  }

  // تست «رجوع الصفحة للفوكس بيقفل حالة المنتقي» اتشال: المسار ده ويب بس
  // (`_webPickerReturn` بيتحط جوه `if (kIsWeb)`، chat_screen.dart:7622)،
  // وتست widget مش بيشغّل ويب. على الموبايل المنتقي بيرجّع نتيجة/إلغاء
  // فالحالة بتتقفل من نفسها، وحاجز الـ٣٠ ثانية هو شبكة الأمان (التست اللي
  // تحت). سيبنا التست القديم كان بيقيس سلوك مش موجود على المنصة دي.
  testWidgets('مهلة الأمان ٣٠ ثانية بتقفل الحالة', (tester) async {
    await pumpChat(tester);
    await openGallery(tester);
    expect(pickerCalls, 1);

    await tester.pump(kPickerTimeout + const Duration(seconds: 1));
    await _settle(tester);

    await openGallery(tester);
    expect(pickerCalls, 2,
        reason: 'المهلة عدّت والحالة لسه معلّقة');

    // المنتقي التاني لسه معلّق (بيفتح بFuture عمره ما بيحل)، فمؤقّت الحاجز
    // بتاعه لسه شغّال. بنعدّي المهلة تاني عشان ما نسيبش Timer معلّق بعد
    // ما الشجرة تتشال.
    await tester.pump(kPickerTimeout + const Duration(seconds: 1));
    await _settle(tester);
  });
}
