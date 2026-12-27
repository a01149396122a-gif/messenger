import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/features/chat/video_recorder_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// شرائح المرفقات: «المعرض» بياخد صور وفيديو، و«كاميرا» بيسأل صورة ولا
/// فيديو.
///
/// الاختبارات دي بتثبت إن الفيديو اللي بيتختار بيوصل رسالة فيديو مبعوتة
/// (مش إن شيت اتفتح): المسار كامل — شريحة ← منتقي ← معاينة ← رفع ←
/// `sendMessage` بميتاداتا فيديو ← فقاعة فيديو في الشات.

/// فقاعة الفيديو بتجدول فريمات (شيمر التحميل)، فـpumpAndSettle بيضرب
/// timeout عليها. بنقدّم وقت محدود بدل ما نستنى سكون مش هيحصل.
Future<void> settleVideo(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugGalleryPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
  });

  tearDown(() {
    MediaService.debugGalleryPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
  });

  /// ١×١ PNG صالحة — الفقاعة بتفك ترميزها فعلاً.
  final Uint8List pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  PickedMedia fakeVideo() => PickedMedia.fromBytes(
        // ٤ بايت كفاية: مفيش فك ترميز فيديو في الاختبار — المسار بيقف عند
        // الرفع، والفحص الحقيقي بيحصل على الجهاز.
        bytes: Uint8List.fromList(<int>[0, 0, 0, 24]),
        name: 'clip.mp4',
        mime: 'video/mp4',
        isVideo: true,
      );

  /// بيسجّل كل رفع ويرجّع مسار جوه الباكت — من غير شبكة.
  List<String> stubUpload() {
    final uploaded = <String>[];
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) async {
      uploaded.add(media.name);
      return 'chat-media/$chatId/$uid/${media.name}';
    };
    return uploaded;
  }

  Future<FakeRepository> openChat(WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(
        repository: repo,
        me: repo.me,
        chat: directChat(),
        // الأذونات ممنوحة: الاختبار مش بيقيس حوار الإذن، بيقيس إن الملف
        // المختار بيوصل رسالة.
        permissionService: PermissionService(gateway: const _Granted()),
      ),
    ));
    await tester.pumpAndSettle();
    // سنيك-بار «مفيش نت» وتلميح التسجيل بيقعدوا فوق الكومبوزر — بنستناهم
    // يمشوا زي المستخدم.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
    return repo;
  }

  Future<void> openChips(WidgetTester tester) async {
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
  }

  testWidgets('فيديو من «المعرض» بيوصل رسالة فيديو مبعوتة', (tester) async {
    final repo = await openChat(tester);
    final uploaded = stubUpload();
    MediaService.debugGalleryPicker = () async => fakeVideo();

    await openChips(tester);
    // ورقة المرفقات بقت ٨ عناصر بأيقونات (ب-١٤): البند اسمه «الصور
    // ومقاطع الفيديو» ومفتاحه `attach-gallery`.
    expect(find.byKey(const ValueKey<String>('attach-gallery')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('attach-gallery')));
    await tester.pumpAndSettle();

    // المنتقي رجّع فيديو، فالمعاينة بتفتح قبل الإرسال — زي أي مرفق.
    expect(find.byTooltip('إرسال'), findsOneWidget,
        reason: 'الفيديو لازم يعدي على المعاينة قبل الإرسال');
    await tester.tap(find.byTooltip('إرسال'));
    await settleVideo(tester);

    expect(uploaded, <String>['clip.mp4'], reason: 'الفيديو اترفع');
    expect(repo.sent, hasLength(1), reason: 'رسالة واحدة اتبعتت');
    final ChatMessage sent = repo.sent.single;
    expect(sent.type, 'file');
    expect(sent.metadata?['mime'], 'video/mp4');
    expect(sent.metadata?['path'], 'chat-media/chat-1/me/clip.mp4');
    expect(sent.isVideo, isTrue,
        reason: 'الرسالة لازم تتعرف كفيديو من الـmime مش تبقى مرفق عادي');
    // وفي الشات نفسه: فقاعة فيديو بمشغل، مش أيقونة مرفق.
    expect(find.byType(VideoBubble), findsOneWidget);
  });

  testWidgets('«المعرض» لسه بيبعت الصور زي الأول', (tester) async {
    // ضغط الصور بيمشي على بلجن مش موجود في الاختبار، فبنفتح «الجودة
    // الأصلية» — نفس المفتاح اللي المستخدم بيستخدمه — والمسار بيكمل.
    AppSettings.instance.imageOriginalQuality.value = true;
    addTearDown(() => AppSettings.instance.imageOriginalQuality.value = false);
    final repo = await openChat(tester);
    stubUpload();
    MediaService.debugGalleryPicker = () async => PickedMedia.fromBytes(
          bytes: pngBytes,
          name: 'photo.png',
          mime: 'image/png',
          isImage: true,
        );

    await openChips(tester);
    await tester.tap(find.byKey(const ValueKey<String>('attach-gallery')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إرسال'), findsOneWidget);
    await tester.tap(find.byTooltip('إرسال'));
    // مش pumpAndSettle: فقاعة الصورة بتحمّل من مسار مش موجود في الاختبار،
    // فالشيمر بتاعها بيلف للأبد. بنقدّم الوقت يدويًا بدل ما نستنى سكون.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final ChatMessage sent = repo.sent.single;
    expect(sent.isImage, isTrue);
    expect(sent.metadata?['mime'], 'image/png');
    expect(find.byType(VideoBubble), findsNothing, reason: 'الصورة مش فيديو');
  });

  testWidgets('«كاميرا» بيسأل: صورة ولا فيديو؟', (tester) async {
    await openChat(tester);
    await openChips(tester);
    await tester.tap(find.byKey(const ValueKey<String>('attach-camera')));
    await tester.pumpAndSettle();

    expect(find.text('صورة'), findsOneWidget);
    expect(find.text('فيديو'), findsOneWidget);
    // مش شيت المرفقات القديم.
    expect(find.text('إرفاق'), findsNothing);
    expect(find.text('التقاط صورة'), findsNothing);
  });

  testWidgets('«فيديو» من الكاميرا بيفتح المسجّل الجوه مش كاميرا النظام',
      (tester) async {
    // المسار الأساسي: كاميرا جوه التطبيق (video_recorder_screen.dart).
    // الاختبار بيثبت إن الاختيار بيدخل المسجّل الجوه — مش إن حزمة الكاميرا
    // شغالة (دي مش موجودة في التست). إرسال الفيديو بعد التسجيل مغطّى في
    // تست «فيديو من المعرض» بنفس مسار _sendVideo.
    final repo = await openChat(tester);
    var recorded = 0;
    var systemCameraAsked = false;
    MediaService.debugCameraPicker = ({required bool video}) async {
      systemCameraAsked = true;
      return fakeVideo();
    };
    debugAvailableCameras = () async => <CameraDescription>[
          const CameraDescription(
            name: 'back',
            lensDirection: CameraLensDirection.back,
            sensorOrientation: 90,
          ),
        ];
    debugRecordVideo = (BuildContext _) async {
      recorded++;
      // المستخدم قفل التسجيل: مفيش إرسال، والاختبار مش بيدخل مسار الرفع.
      return null;
    };
    addTearDown(() {
      debugAvailableCameras = null;
      debugRecordVideo = null;
    });

    await openChips(tester);
    await tester.tap(find.byKey(const ValueKey<String>('attach-camera')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فيديو'));
    await settleVideo(tester);

    expect(recorded, 1, reason: 'اختيار «فيديو» لازم يفتح المسجّل الجوه');
    expect(systemCameraAsked, isFalse,
        reason: 'المسجّل الجوه موجود — مفيش سبب نروح لكاميرا النظام');
    expect(repo.sent, isEmpty, reason: 'المستخدم قفل التسجيل، مفيش رسالة');
  });

  testWidgets('كاميرا مش مدعومة: بيرجع لكاميرا النظام', (tester) async {
    final repo = await openChat(tester);
    final uploaded = stubUpload();
    var askedForVideo = false;
    MediaService.debugCameraPicker = ({required bool video}) async {
      askedForVideo = video;
      return fakeVideo();
    };
    debugAvailableCameras = () async => const <CameraDescription>[];
    addTearDown(() => debugAvailableCameras = null);

    await openChips(tester);
    await tester.tap(find.byKey(const ValueKey<String>('attach-camera')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فيديو'));
    await tester.pumpAndSettle();

    expect(askedForVideo, isTrue,
        reason: 'الـfallback لازم يفتح كاميرا الفيديو مش كاميرا الصور');
    expect(find.byTooltip('إرسال'), findsOneWidget);
    await tester.tap(find.byTooltip('إرسال'));
    await settleVideo(tester);

    expect(uploaded, <String>['clip.mp4']);
    expect(repo.sent.single.isVideo, isTrue);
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
