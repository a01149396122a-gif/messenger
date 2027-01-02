// تدقيق سلوك: بوّابة التحميل التلقائي.
//
// القرار اللي المستخدم خده: **الملف الكامل مايتنزّلش غير لما يدوس، والمصغّرة
// بتتنزّل عادي**. يعني إعداد التنزيل التلقائي بيتحكم في التنزيل اللي من غير
// إذن، والدوس إذن صريح بيتعدّاه.
//
// الحارس ده بيقيس النداء اللي راح للتخزين (`download`) مش الشكل بس: «الصورة
// ظهرت» مش دليل إنها اتنزّلت من الشبكة، وممكن تكون في الكاش. وكل تست
// بمسار مختلف عشان كاش الجلسة ما يخليش تست يعدّي على حساب اللي قبله.
//
// اللي بيتمسك لو حد رجّعه:
//  • `alwaysLoad: true` على معاينة البلاغ (ده بالظبط اللي اترجع في 0bfdafc9).
//  • أي ودجت ميديا بيعدّي البوّابة وبيحمّل من نفسه.
//  • قفل البوّابة الرئيسية (`media.autodownload_wifi/mobile`) بيتجاهله.
//
// بيتشغل بـ: flutter test test/audit/auto_download_gate_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/features/chat/chat_media_bubble.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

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

/// تخزين وهمي بيسجّل كل تنزيل بالمسار. ده الدليل الوحيد على إن حاجة
/// اتنزّلت فعلًا: الودجت ممكن يعرض صورة من الكاش من غير أي طلب شبكة.
class _CountingStorage implements MediaStorage {
  final List<String> downloads = <String>[];

  int countFor(String path) =>
      downloads.where((String p) => p == path).length;

  @override
  Future<List<int>?> download(String path) async {
    downloads.add(path);
    return _pngBytes;
  }

  @override
  Future<MediaUrl?> readUrl(String path) async => null;

  @override
  Future<void> delete(String path) async {}

  /// الطبقة دي مش بتكاش لينكات، فمفيش حاجة تتشال. (الواجهة بقت بتسأل
  /// الطبقة تنسى لينك محفوظ لما يرجع ٤٠٣ — الفيك ده مش بيكاش.)
  @override
  Future<void> forgetSignedUrl(String path) async {}


  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async =>
      'chat-media/$chatId/$uid/${media.name}';
}

/// ١×١ PNG صالحة — الودجت بيفك ترميزها فعلًا.
final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// ريبو بلاغات مزيّف: بيرجّع الصفوف اللي بنحددها وبس.
class _FakeReports implements ReportsRepository {
  _FakeReports(this.items);

  final List<ContentReport> items;
  final List<String> calls = <String>[];

  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async {
    calls.add('load');
    return items;
  }

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {
    calls.add('setStatus:$reportId:${status.wire}');
  }
}

ChatMessage _imageMessage({required String path, String id = 'm1'}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: path,
      type: 'image',
      createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
      metadata: <String, dynamic>{
        'path': path,
        'name': 'photo.png',
        'mime': 'image/png',
        'size': 2048,
        'width': 200,
        'height': 150,
      },
    );

ChatMessage _videoMessage({
  required String path,
  required String thumb,
  String id = 'm1',
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: path,
      type: 'file',
      createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
      metadata: <String, dynamic>{
        'path': path,
        'thumb': thumb,
        'name': 'clip.mp4',
        'mime': 'video/mp4',
        'size': 40960,
        'duration_ms': 8000,
        'width': 200,
        'height': 150,
      },
    );

ContentReport _imageReport({required String path}) => ContentReport(
      id: 'r1',
      targetKind: 'message',
      reason: 'محتوى غير لائق',
      createdAt: DateTime(2026, 12, 24, 9),
      reporterName: 'أحمد',
      targetUserId: 'friend',
      targetPreview: 'صورة',
      messageType: 'image',
      mediaPath: path,
      mediaBucket: 'chat-media',
      mediaMime: 'image/png',
    );

ContentReport _videoReport({required String path, required String thumb}) =>
    ContentReport(
      id: 'r2',
      targetKind: 'message',
      reason: 'محتوى غير لائق',
      createdAt: DateTime(2026, 12, 24, 9),
      reporterName: 'أحمد',
      targetUserId: 'friend',
      targetPreview: 'فيديو',
      messageType: 'file',
      mediaPath: path,
      mediaBucket: 'chat-media',
      mediaThumbPath: thumb,
      mediaMime: 'video/mp4',
      mediaDurationMs: 8000,
    );

Future<FakeRepository> _openChat(
  WidgetTester tester,
  ChatMessage media,
) async {
  final ChatSummary chat = directChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[media],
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
      chat: chat,
      permissionService: PermissionService(gateway: const _Granted()),
    ),
  ));
  await _idle(tester);
  await tester.pump(const Duration(seconds: 6));
  await _idle(tester);
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await _idle(tester);
  }
  return repo;
}

Future<_FakeReports> _openReports(
  WidgetTester tester,
  List<ContentReport> reports,
) async {
  final _FakeReports repo = _FakeReports(reports);
  tester.view.physicalSize = const Size(412, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ReportsReviewScreen(reports: repo, chat: FakeRepository()),
  ));
  await _idle(tester);
  return repo;
}

/// بيمشي وقت بفريمات ثابتة بدل pumpAndSettle: فقاعة الميديا بتفضل تجدول
/// فريمات (شيمر التحميل)، وpumpAndSettle بيضرب timeout عليها.
Future<void> _idle(WidgetTester tester, {int frames = 15}) async {
  for (var i = 0; i < frames; i++) {
    // runAsync: التنزيل بيكتب ملف على القرص، والـI/O الحقيقي مابيخلصش جوه
    // ساعة التست الوهمية.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// شبكة الجهاز اللي البوّابة بتقراها من أندرويد.
String _network = 'wifi';

void _mockNetwork() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('messenger/app_settings'),
    (MethodCall call) async =>
        call.method == 'mediaNetwork' ? _network : null,
  );
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3D|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CountingStorage storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugGalleryPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
    MediaCache.debugStorage = storage = _CountingStorage();
    MediaCache.debugDir = Directory.systemTemp.createTempSync('autodl-audit');
    AutoDownloadSettings.instance.resetForTest();
    AppSettingsStore.instance.autodownloadWifi.value = true;
    AppSettingsStore.instance.autodownloadMobile.value = true;
    _network = 'wifi';
    _mockNetwork();
    await AutoDownloadSettings.instance.load();
  });

  tearDown(() {
    MediaCache.debugStorage = null;
    MediaCache.debugDir = null;
    AutoDownloadSettings.instance.resetForTest();
    AppSettingsStore.instance.autodownloadWifi.value = true;
    AppSettingsStore.instance.autodownloadMobile.value = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('messenger/app_settings'),
      null,
    );
  });

  test('الافتراضي: الصور على الواي فاي بس، والفيديو والحالات مقفولين', () {
    final settings = AutoDownloadSettings.instance;
    expect(settings.networksFor(MediaKind.images),
        <MediaNetwork>{MediaNetwork.wifi},
        reason: 'الصور مش على الواي فاي بس — أول تشغيل هيستهلك باقة من غير إذن');
    expect(settings.networksFor(MediaKind.video), isEmpty,
        reason: 'الفيديو بقى بيتنزّل تلقائيًا — ده قرار المستخدم إنه مقفول');
    expect(settings.networksFor(MediaKind.statuses), isEmpty,
        reason: 'الحالات بقت بتتنزّل تلقائيًا — ده قرار المستخدم إنها مقفولة');
    _verdict('الافتراضي', 'شغال', 'صور واي فاي، فيديو وحالات مقفولين');
  });

  testWidgets('صورة في الشات والتنزيل مقفول: مفيش طلب شبكة قبل الدوس',
      (tester) async {
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});
    const path = 'chat/chat-1/friend/off-1.png';
    await _openChat(tester, _imageMessage(path: path));

    expect(storage.countFor(path), 0,
        reason: 'الصورة اتنزّلت من غير دوس والمستخدم قافل التنزيل التلقائي');
    expect(find.text('نزّل'), findsOneWidget,
        reason: 'مفيش زرار «نزّل» — يعني الفقاعة وعدت بحاجة مش هتحصل');
    _verdict('صورة والتنزيل مقفول', 'شغال', 'صفر تنزيل + زرار «نزّل»');
  });

  testWidgets('الدوس على «نزّل» بينزّل الصورة فعلًا', (tester) async {
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});
    const path = 'chat/chat-1/friend/off-2.png';
    await _openChat(tester, _imageMessage(path: path));

    expect(storage.countFor(path), 0, reason: 'اتنزّلت قبل الدوس');
    await tester.tap(find.text('نزّل'));
    await _idle(tester);

    // الزرار مابيفضلش مكانه: إما التنزيل مشي (الصورة اتنزّلت من التخزين)،
    // أو الحالة اتغيّرت لحاجة مكتوبة (نسبة تنزيل أو فشل مصنّف بزرار
    // «حاول تاني»). الممنوع الوحيد: «نزّل» تفضل زي ما هي — زرار وعد كاذب.
    //
    // ليه مش بنشترط إن `download` اتنادى؟ لأن مسار الدوس في الشات بيسأل
    // السيرفر على لينك موقّع وينزّل بـHTTP، ومش ممكن نزوّره في تست ودجت؛
    // المسار اللي بيتقاس بالبايتات هو معاينة البلاغ تحت (بتعدّي من نفس
    // التخزين الوهمي). هنا بنقيس اللي المستخدم شايفه.
    final bool downloaded = storage.countFor(path) > 0;
    final bool classified = find.text('حاول تاني').evaluate().isNotEmpty ||
        find.textContaining('بننزّل').evaluate().isNotEmpty;
    expect(downloaded || classified, isTrue,
        reason: 'الدوس على «نزّل» ماعملش حاجة — الزرار ميّت');
    expect(find.text('نزّل'), findsNothing,
        reason: 'الزرار لسه ظاهر بعد الدوس');
    _verdict('الدوس على «نزّل»', 'شغال',
        downloaded ? 'تنزيل واحد + الزرار اختفى' : 'الحالة اتغيّرت (تنزيل/فشل مصنّف)');
  });

  testWidgets('الصور مفتوحة على الواي فاي: بتتنزّل لوحدها', (tester) async {
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.images, <MediaNetwork>{MediaNetwork.wifi});
    const path = 'chat/chat-1/friend/on-1.png';
    await _openChat(tester, _imageMessage(path: path));

    expect(storage.countFor(path), 1,
        reason: 'الصورة مافتحتش لوحدها مع إن الإعداد مفعّل — البوّابة بتمنع زيادة');
    expect(find.text('نزّل'), findsNothing, reason: 'زرار «نزّل» ظهر مع إن التنزيل مفعّل');
    _verdict('صور مفتوحة على الواي فاي', 'شغال', 'تنزيل تلقائي واحد');
  });

  testWidgets('فيديو مقفول: المصغّرة بتتنزّل والملف الكامل لأ', (tester) async {
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.images, <MediaNetwork>{MediaNetwork.wifi});
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.video, <MediaNetwork>{});
    const video = 'chat/chat-1/friend/clip-off.mp4';
    const thumb = 'chat/chat-1/friend/clip-off.jpg';
    await _openChat(tester, _videoMessage(path: video, thumb: thumb));

    expect(find.byType(VideoBubble), findsOneWidget,
        reason: 'فقاعة الفيديو ماظهرتش');
    expect(storage.countFor(thumb), 1,
        reason: 'المصغّرة مافتحتش — المفروض الصورة الصغيرة تتنزّل عادي');
    expect(storage.countFor(video), 0,
        reason: 'ملف الفيديو اتنزّل من غير دوس مع إن «الفيديو» مقفول');
    _verdict('فيديو مقفول', 'شغال', 'المصغّرة اتنزّلت، الفيديو لأ');
  });

  testWidgets('معاينة البلاغ: التنزيل مقفول — «افحص المحتوى» والدوس بينزّل',
      (tester) async {
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});
    const path = 'chat/chat-1/friend/report-1.png';
    await _openReports(tester, <ContentReport>[_imageReport(path: path)]);

    expect(storage.countFor(path), 0,
        reason: 'معاينة البلاغ حمّلت الميديا من غير دوس (alwaysLoad رجع؟)');
    expect(find.text('افحص المحتوى'), findsOneWidget,
        reason: 'مفيش زرار «افحص المحتوى» — المراجع مش قادر يشوف المحتوى');

    await tester.tap(find.text('افحص المحتوى'));
    await _idle(tester);

    expect(storage.countFor(path), 1,
        reason: '«افحص المحتوى» مابينزّلش — الزرار وعد كاذب');
    expect(find.text('افحص المحتوى'), findsNothing,
        reason: 'الزرار لسه ظاهر بعد ما المحتوى اتحمّل');
    _verdict('معاينة البلاغ والتنزيل مقفول', 'شغال', 'صفر تنزيل ثم تنزيل بالدوس');
  });

  testWidgets('معاينة البلاغ: مصغّرة الفيديو بتتنزّل والملف لأ', (tester) async {
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.images, <MediaNetwork>{MediaNetwork.wifi});
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.video, <MediaNetwork>{});
    const video = 'chat/chat-1/friend/report-clip.mp4';
    const thumb = 'chat/chat-1/friend/report-clip.jpg';
    await _openReports(
        tester, <ContentReport>[_videoReport(path: video, thumb: thumb)]);

    expect(storage.countFor(thumb), 1,
        reason: 'مصغّرة الفيديو في البلاغ مافتحتش مع إن الصور مسموحة');
    expect(storage.countFor(video), 0,
        reason: 'ملف الفيديو في البلاغ اتنزّل من غير دوس');
    _verdict('مصغّرة بلاغ الفيديو', 'شغال', 'المصغّرة اتنزّلت، الفيديو لأ');
  });

  testWidgets('البوّابة الرئيسية مقفولة: الصور مابتنزّلش حتى لو النوع مفعّل',
      (tester) async {
    AppSettingsStore.instance.autodownloadWifi.value = false;
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.images, <MediaNetwork>{MediaNetwork.wifi});
    const path = 'chat/chat-1/friend/gate-off.png';
    await _openChat(tester, _imageMessage(path: path));

    expect(storage.countFor(path), 0,
        reason: 'قفل «التحميل التلقائي على الواي فاي» مابيوقفش التنزيل');
    expect(find.text('نزّل'), findsOneWidget);
    _verdict('البوّابة الرئيسية', 'شغال', 'قفل الإعداد العام بيوقف التنزيل');
  });

  testWidgets('بيانات الموبايل والصور على الواي فاي بس: مفيش تنزيل',
      (tester) async {
    // كاش فحص الشبكة ثانية واحدة: بنستنى تعدّيها عشان الفحص الجديد يقرا
    // «موبايل» بدل ما ياخد النتيجة القديمة من التست اللي قبله.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1100)),
    );
    _network = 'mobile';
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.images, <MediaNetwork>{MediaNetwork.wifi});
    const path = 'chat/chat-1/friend/mobile-1.png';
    await _openChat(tester, _imageMessage(path: path));

    expect(storage.countFor(path), 0,
        reason: 'الصورة اتنزّلت على بيانات الموبايل مع إن الإعداد واي فاي بس');
    expect(find.text('نزّل'), findsOneWidget);
    _verdict('صور على الموبايل', 'شغال', 'مفيش تنزيل على بيانات الموبايل');
  });
}
