// ضغط الصور قبل الرفع: ١٦٠٠px/٨٠ للكبيرة، الصغيرة مش بتتلمس، مفتاح «الجودة
// الأصلية» بيوقف الضغط، وسقف الحجم بيتقال قبل الرفع مش بعده.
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
  });

  tearDown(() {
    AppSettings.instance.imageOriginalQuality.value = false;
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
  });

  group('قرار الضغط', () {
    test('صورة ٤٠٠٠px بتتصغّر لأطول ضلع ١٦٠٠', () {
      expect(MediaService.sendMaxEdge, 1600);
      expect(MediaService.sendQuality, 80);
      final ({int width, int height}) target =
          ImageCompressor.targetSize(4000, 3000,
              maxEdge: MediaService.sendMaxEdge);
      expect(target.width, 1600);
      expect(target.height, 1200);
    });

    test('صورة ٨٠٠px مابتتلمسش: مفيش تكبير ومفيش إعادة ترميز', () async {
      final PickedMedia small = PickedMedia.fromBytes(
        bytes: Uint8List(300 * 1024),
        name: 'small.jpg',
        mime: 'image/jpeg',
        isImage: true,
        width: 800,
        height: 600,
      );
      final PreparedImage prepared =
          await MediaService.instance.prepareImageForSend(small);
      expect(prepared.compressed, isNull,
          reason: 'أصغر من الحد: مفيش نسخة مضغوطة');
      expect(prepared.preferred.size, small.size);
    });

    test('مفتاح «الجودة الأصلية» بيوقف الضغط خالص', () async {
      AppSettings.instance.imageOriginalQuality.value = true;
      final PickedMedia big = PickedMedia.fromBytes(
        bytes: Uint8List(300 * 1024),
        name: 'big.jpg',
        mime: 'image/jpeg',
        isImage: true,
        width: 4000,
        height: 3000,
      );
      final PreparedImage prepared =
          await MediaService.instance.prepareImageForSend(big);
      expect(prepared.compressed, isNull,
          reason: 'المفتاح مفتوح: مفيش أي محاولة ضغط');
      expect(prepared.preferred.size, big.size);
    });
  });

  testWidgets('ملف أكبر من السقف: رسالة بالحجم والحد قبل الرفع', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    final List<PickedMedia> uploads = <PickedMedia>[];
    // ملف (مش صورة) أكبر من السقف: ده اللي بيحصل لما المستخدم يختار
    // مستند ضخم. الصورة بتتضغط قبل الفحص، فالفحص هنا على اللي هيتبعت فعلًا.
    // صورة مقاسها صغير (٨٠٠px) وحجمها المعلن فوق السقف: بتعدي الضغط
    // زي ما هي، وبعدين الفحص بيوقف الرفع قبل ما يبدأ.
    MediaService.debugGalleryPicker = () async => PickedMedia(
          file: File('test/assets/exif/photo_plain.jpg'),
          name: 'big.jpg',
          mime: 'image/jpeg',
          size: MediaService.maxUploadBytes + (48 * 1024 * 1024),
          isImage: true,
          width: 800,
          height: 600,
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
    await tester.tap(find.text('الصور ومقاطع الفيديو'));
    await _settle(tester);
    // قراءة مقاس الصورة من الملف ليها مهلة قصيرة: بنقدّم الساعة عشان
    // شاشة المعاينة تفتح.
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    await tester.tap(find.byTooltip('إرسال'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(uploads, isEmpty, reason: 'الرفع ما بدأش أصلًا');
    expect(repo.sent, isEmpty);
    expect(find.textContaining('الحد'), findsOneWidget,
        reason: 'الرسالة بتقول الحد، مش «فشل» مبهمة');
    expect(find.textContaining('مش هينفع يتبعت'), findsOneWidget);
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
