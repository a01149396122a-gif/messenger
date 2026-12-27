// ملف (PDF) من زر «المعرض» بيتبعت كملف، مش فيديو — والإنكودر لو رجّع صفر
// بايت الأصل هو اللي بيتبعت بدل ملف فاضي.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/image_compressor.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/permission_service.dart';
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

  testWidgets('ملف PDF من «المعرض» بيتبعت كملف مش فيديو', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    final List<PickedMedia> uploads = <PickedMedia>[];
    MediaService.debugGalleryPicker = () async => PickedMedia(
          file: File('test/assets/exif/photo_plain.jpg'),
          name: 'عقد.pdf',
          mime: 'application/pdf',
          size: 40 * 1024,
        );
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) async {
      uploads.add(media);
      return 'chat-media/$chatId/$uid/${media.name}';
    };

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
    await tester.tap(find.byKey(const ValueKey<String>('attach-gallery')));
    await _settle(tester);

    expect(find.text('بنجهّز الفيديو… ٠٪'), findsNothing,
        reason: 'الملف مش فيديو: مفيش مسار فيديو');
    expect(find.text('عقد.pdf'), findsWidgets, reason: 'شاشة معاينة الملف');

    await tester.tap(find.byTooltip('إرسال'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(uploads.single.mime, 'application/pdf',
        reason: 'اترفع كملف بنوعه الصح');
    expect(repo.sent.single.isFile, isTrue);
    expect(repo.sent.single.isVideo, isFalse);
  });

  test('إنكودر بيرجّع صفر بايت: الأصل هو اللي بيتبعت', () async {
    final PickedMedia big = PickedMedia.fromBytes(
      bytes: Uint8List(300 * 1024),
      name: 'photo.jpg',
      mime: 'image/jpeg',
      isImage: true,
      width: 4000,
      height: 3000,
    );
    MediaService.debugCompress = (PickedMedia media) async => CompressedImage(
          bytes: Uint8List(0),
          name: 'photo.webp',
          mime: 'image/webp',
          size: 0,
          originalSize: media.size,
        );

    final PreparedImage prepared =
        await MediaService.instance.prepareImageForSend(big);

    expect(prepared.compressed, isNull,
        reason: 'ملف فاضي مش نسخة صالحة');
    expect(prepared.preferred.size, big.size,
        reason: 'الأصل بيتبعت، مش ملف صفر بايت');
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
