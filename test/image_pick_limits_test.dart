import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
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

/// سقف الخام مقابل حد الإرسال.
///
/// صورة ٢٠ ميجا من موبايل حديث بتتصغّر لـ٢ وتتبعت. لما الحد اتوحّد على ١٥
/// قبل الضغط، الصورة دي بقت تترفض وقت الاختيار — رجوع لسلوك كان شغال.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('pick_limits');
  });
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
  tearDownAll(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  /// ملف بحجم معيّن من غير ما نكتب البايتات (sparse) — التست بيقيس الحجم بس.
  XFile sizedFile(String name, int bytes) {
    final File file = File('${tmp.path}/$name');
    final RandomAccessFile raf = file.openSync(mode: FileMode.write);
    raf.truncateSync(bytes);
    raf.closeSync();
    return XFile(file.path, name: name);
  }

  test('صورة ٢٠ ميجا بتعدي وقت الاختيار — الحد ١٥ على الناتج مش على الخام',
      () async {
    final PickedMedia? media = await MediaService.instance
        .imageFromXFile(sizedFile('photo.jpg', 20 * 1024 * 1024));
    expect(media, isNotNull);
    expect(media!.size, 20 * 1024 * 1024);
    expect(media.mime, 'image/jpeg');
  });

  test('صورة ٦٠ ميجا بترفض بسقف الخام (٥٠) مش بحد الإرسال', () async {
    await expectLater(
      MediaService.instance
          .imageFromXFile(sizedFile('huge.jpg', 60 * 1024 * 1024)),
      throwsA(isA<MediaTooLarge>().having(
        (MediaTooLarge e) => e.limit,
        'limit',
        MediaService.rawImageMaxBytes,
      )),
    );
  });

  test('GIF ٢٠ ميجا بترفض بـ١٥ — مش بيتضغط فمفيش فرصة تانية', () async {
    await expectLater(
      MediaService.instance
          .imageFromXFile(sizedFile('anim.gif', 20 * 1024 * 1024)),
      throwsA(isA<MediaTooLarge>().having(
        (MediaTooLarge e) => e.limit,
        'limit',
        MediaService.imageMaxBytes,
      )),
    );
  });

  testWidgets(
      '«الجودة الأصلية» مفتوحة: صورة ٢٠ ميجا بتترفض عند الإرسال بالرقم، مش بالسيرفر',
      (tester) async {
    // الأصل بيتقاس بـ١٥ وقت الإرسال (مفيش ضغط)، والخام مسموح لـ٥٠ —
    // فالصورة بتوصل للمعاينة، والرفض بيحصل قبل الرفع برسالة فيها الحد.
    AppSettings.instance.imageOriginalQuality.value = true;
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
          name: 'big.jpg',
          mime: 'image/jpeg',
          size: 20 * 1024 * 1024,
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
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    await tester.tap(find.byTooltip('إرسال'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(uploads, isEmpty, reason: 'الرفع ما بدأش أصلًا');
    expect(repo.sent, isEmpty);
    expect(find.textContaining('الحد'), findsOneWidget,
        reason: 'الرسالة بتطبع الحد الحقيقي (١٥)');
  });
}
