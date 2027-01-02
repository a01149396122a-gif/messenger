// صورة الـoutbox الفورية: الفقاعة بتظهر بالملف المحلي قبل ما الرفع يخلص،
// وبعد الرفع بتتشال وتسيب مكانها الرسالة الحقيقية.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettings.instance.imageOriginalQuality.value = false;
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
    MediaService.debugCompress = null;
  });

  tearDown(() {
    AppSettings.instance.imageOriginalQuality.value = false;
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
    MediaService.debugCompress = null;
  });

  testWidgets('الصورة بتبان في المحادثة فورًا قبل ما الرفع يخلص',
      (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    final Uint8List bytes = File('test/assets/exif/photo_plain.jpg')
        .readAsBytesSync();
    MediaService.debugGalleryPicker = () async => PickedMedia.fromBytes(
          bytes: bytes,
          name: 'صورة.jpg',
          mime: 'image/jpeg',
          isImage: true,
          width: 1200,
          height: 900,
        );
    // الرفع معلّق: بنمسك اللحظة اللي ما بين «دوس إرسال» و«خلص الرفع».
    final Completer<String> upload = Completer<String>();
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) =>
        upload.future;

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: directChat(),
      permissionService: PermissionService(gateway: const _Granted()),
    )));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await _settle(tester);
    }

    await tester.tap(find.byTooltip('مرفقات').first);
    await _settle(tester);
    await tester.tap(find.text('الصور ومقاطع الفيديو'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    await tester.tap(find.byTooltip('إرسال'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // لسه بيرفع: الفقاعة موجودة وبتحمل الصورة المحلية نفسها.
    expect(find.text('بيترفع…'), findsOneWidget,
        reason: 'نسبة الرفع باينة جوه الفقاعة');
    final Finder localImage = find.byWidgetPredicate(
      (Widget w) => w is Image && w.image is MemoryImage,
    );
    expect(localImage, findsWidgets,
        reason: 'الصورة المحلية معروضة قبل ما الرفع يخلص');

    // الرفع خلص: الفقاعة المؤقتة بتتشال والرسالة الحقيقية بتحل مكانها.
    upload.complete('chat-media/chat-1/me/صورة.jpg');
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('بيترفع…'), findsNothing,
        reason: 'الفقاعة المؤقتة اتشالت بعد الرفع');
    expect(repo.sent, isNotEmpty, reason: 'الرسالة الحقيقية اتبعتت');
    expect(repo.sent.first.isImage, isTrue);
  });
}

/// كل الأذونات ممنوحة، من غير منصة.
class _Granted implements PermissionGateway {
  const _Granted();

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.granted;

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.granted;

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
