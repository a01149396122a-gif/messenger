// مصغّرة الصورة وقت الإرسال: بتترفع مع الصورة، والأصل مش بيتنزّل غير بالدوس.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/image_compressor.dart';
import 'package:messenger/data/image_thumbnail.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// أصغر PNG ممكن (١×١): البايتات المهمة إنها صورة صالحة.
final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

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

/// بتبعت صورة من «المعرض» وبترجّع الرسالة اللي اتسجلت + الرفعات اللي حصلت.
Future<({ChatMessage sent, List<PickedMedia> uploads})> _sendImage(
  WidgetTester tester, {
  MediaUploadOverride? uploadOverride,
}) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
      ],
    },
  );
  final List<PickedMedia> uploads = <PickedMedia>[];
  MediaService.debugGalleryPicker = () async => PickedMedia.fromBytes(
        bytes: _pngBytes,
        name: 'photo.png',
        mime: 'image/jpeg',
        isImage: true,
        originalSize: 200 * 1024,
      );
  MediaService.debugUpload = uploadOverride ??
      ({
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
  await tester.tap(find.byTooltip('إرسال'));
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return (sent: repo.sent.single, uploads: uploads);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
    ImageThumbnail.debugEncoder = null;
  });

  tearDown(() {
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
    ImageThumbnail.debugEncoder = null;
  });

  testWidgets('الصورة بتتبعت ومعاها مصغّرة أصغر بكتير، والأصل لوحده',
      (tester) async {
    ImageThumbnail.debugEncoder = ({
      File? file,
      Uint8List? bytes,
      required String name,
      required String mime,
    }) async =>
        CompressedImage(
          bytes: Uint8List(1800),
          name: ImageThumbnail.nameFor(name),
          mime: 'image/webp',
          size: 1800,
          originalSize: 200 * 1024,
        );

    final result = await _sendImage(tester);

    expect(result.uploads.length, 2,
        reason: 'رفعتين: الأصل والمصغّرة — كل واحدة مسار لوحدها');
    final PickedMedia thumb = result.uploads.last;
    expect(thumb.mime, 'image/webp');
    expect(thumb.name, endsWith('_thumb.webp'));
    expect(thumb.size, lessThan(20 * 1024),
        reason: 'المصغّرة بضعة كيلوبايت — ده اللي بيتنزّل في الشبكة');

    final Map<String, dynamic>? meta = result.sent.metadata;
    expect(meta?['thumb'], endsWith('_thumb.webp'),
        reason: 'مسار المصغّرة في ميتاداتا الرسالة');
    expect(meta?['thumb'], isNot(meta?['path']),
        reason: 'الأصل والمصغّرة مسارين مختلفين: المعرض بينزّل المصغّرة بس');
  });

  testWidgets('رفع المصغّرة بيبدأ قبل اكتمال رفع الأصل', (tester) async {
    ImageThumbnail.debugEncoder = ({
      File? file,
      Uint8List? bytes,
      required String name,
      required String mime,
    }) async =>
        CompressedImage(
          bytes: Uint8List(1800),
          name: ImageThumbnail.nameFor(name),
          mime: 'image/webp',
          size: 1800,
          originalSize: 200 * 1024,
        );

    bool originalFinished = false;
    bool thumbStartedBeforeOriginalFinished = false;
    final result = await _sendImage(
      tester,
      uploadOverride: ({
        required String chatId,
        required String uid,
        required PickedMedia media,
      }) async {
        if (media.name.endsWith('_thumb.webp')) {
          thumbStartedBeforeOriginalFinished = !originalFinished;
          return 'chat-media/$chatId/$uid/${media.name}';
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
        originalFinished = true;
        return 'chat-media/$chatId/$uid/${media.name}';
      },
    );

    expect(result.sent.metadata?['thumb'], endsWith('_thumb.webp'));
    expect(
      thumbStartedBeforeOriginalFinished,
      isTrue,
      reason: 'رفع المصغّرة والأصل لازم يتداخلوا بدل انتظار الأصل أولًا',
    );
  });

  testWidgets('فشل توليد المصغّرة مش بيمنع الإرسال', (tester) async {
    // الإنكودر بيرجّع null: مش قادر يولّد مصغّرة.
    ImageThumbnail.debugEncoder = ({
      File? file,
      Uint8List? bytes,
      required String name,
      required String mime,
    }) async =>
        null;

    final result = await _sendImage(tester);

    expect(result.sent.isImage, isTrue, reason: 'الصورة اتبعتت عادي');
    expect(result.uploads.length, 1, reason: 'الأصل بس');
    expect(result.sent.metadata?.containsKey('thumb'), isFalse,
        reason: 'مفيش مصغّرة، ومفيش مسار وهمي في الميتاداتا');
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
