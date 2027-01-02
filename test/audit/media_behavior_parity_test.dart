// تدقيق سلوك: الميديا — كل مسار من الواجهة الحقيقية، والنتيجة بتتقاس على
// النداء اللي راح للخدمة (رفع/إرسال) أو على اللي المستخدم شايفه.
//
// فخاخ لازم تتجنبها (اتقابلت فعلًا وأنا بكتب التست ده):
//  • التوست بيعوم فوق آخر رسالة وبيمنع الضغط المطول عليها — استنى ٥ ثواني
//    قبل أي ضغط على رسالة واحدة في شات فاضي.
//  • فقاعة الصورة بتفضل تجدول فريمات (شيمر التحميل)، فـpumpAndSettle
//    بيضرب timeout. استخدم pump بوقت ثابت.
//  • القائمة ليها قفل ٥٠٠ms بالساعة الحقيقية بين فتحين.
//
// بيتشغل بـ: flutter test test/audit/media_behavior_parity_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_media_bubble.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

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

/// تخزين وهمي: بيرجّع نفس بايتات PNG لأي مسار، فالصورة بتتحمّل وتتعرض
/// من غير شبكة.
class _FakeStorage implements MediaStorage {
  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async =>
      'chat-media/$chatId/$uid/${media.name}';

  @override
  Future<MediaUrl?> readUrl(String path) async => null;

  @override
  Future<List<int>?> download(String path) async => _pngBytes;

  @override
  Future<void> delete(String path) async {}

  /// الطبقة دي مش بتكاش لينكات، فمفيش حاجة تتشال. (الواجهة بقت بتسأل
  /// الطبقة تنسى لينك محفوظ لما يرجع ٤٠٣ — الفيك ده مش بيكاش.)
  @override
  Future<void> forgetSignedUrl(String path) async {}

}

/// ١×١ PNG صالحة — الفقاعة بتفك ترميزها فعلاً.
final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

PickedMedia _fakeImage(String name) => PickedMedia.fromBytes(
      bytes: _pngBytes,
      name: name,
      mime: 'image/png',
      isImage: true,
    );

PickedMedia _fakeVideo(String name) => PickedMedia.fromBytes(
      // ٤ بايت كفاية: مفيش فك ترميز فيديو في الاختبار.
      bytes: Uint8List.fromList(<int>[0, 0, 0, 24]),
      name: name,
      mime: 'video/mp4',
      isVideo: true,
    );

/// بيسجّل كل رفع ويرجّع مسار جوه الباكت — من غير شبكة.
List<String> _stubUpload() {
  final List<String> uploaded = <String>[];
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

ChatMessage _media({
  String id = 'm1',
  int seq = 1,
  String senderId = 'friend',
  required String path,
  required String name,
  String mime = 'image/png',
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: senderId,
      content: path,
      type: mime.startsWith('video') ? 'file' : 'image',
      createdAt: DateTime.now().subtract(const Duration(minutes: 3)),
      metadata: <String, dynamic>{
        'path': path,
        'name': name,
        'mime': mime,
        'size': 2048,
        'width': 200,
        'height': 150,
      },
    );

Future<FakeRepository> _openChat(
  WidgetTester tester, {
  List<ChatMessage>? messages,
}) async {
  final ChatSummary chat = directChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: messages ??
          <ChatMessage>[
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
      chat: chat,
      permissionService: PermissionService(gateway: const _Granted()),
    ),
  ));
  await _idle(tester);
  // سنيك-بار «مفيش نت» وتلميح التسجيل بيقعدوا فوق الكومبوزر.
  await tester.pump(const Duration(seconds: 6));
  await _idle(tester);
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await _idle(tester);
  }
  return repo;
}

/// بيفتح شرائح المرفقات.
/// بيفتح ورقة المرفقات (AttachSheet — بوتوم شيت زي واتساب، مش شرائح
/// فوق الكومبوزر: chat_screen.dart:11624). البند اللي بيفتح المعرض اسمه
/// «الصور ومقاطع الفيديو» (attach_sheet.dart:167).
Future<void> _chips(WidgetTester tester) async {
  await tester.tap(find.byTooltip('مرفقات').first);
  await _idle(tester);
}

/// بيمشي وقت بفريمات ثابتة بدل pumpAndSettle.
///
/// فقاعة الصورة/الفيديو بتفضل تجدول فريمات (شيمر التحميل)، وpumpAndSettle
/// بيضرب timeout عليها.
Future<void> _idle(WidgetTester tester, {int frames = 15}) async {
  for (var i = 0; i < frames; i++) {
    // runAsync: تحميل الصورة بيكتب ملف على القرص، والـI/O الحقيقي مابيخلصش
    // جوه ساعة التست الوهمية — لازم وقت من الحلقة الحقيقية.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// بيمشي مسار الإرسال: معاينة ← «إرسال».
Future<void> _sendFromPreview(WidgetTester tester) async {
  expect(find.byTooltip('إرسال'), findsOneWidget,
      reason: 'المعاينة مافتحتش قبل الإرسال');
  await tester.tap(find.byTooltip('إرسال'));
  // مش pumpAndSettle: فقاعة الميديا بتفضل تجدول فريمات (شيمر التحميل).
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// بيفتح عارض الوسائط من فقاعة الصورة.
///
/// أول دوسة على صورة مش محمّلة عندها بتعمل «نزّل» (التحميل التلقائي مقفول
/// في التست)، فبندوس لحد ما العارض يفتح — والقاعدة إنه لازم يفتح.
Finder _imageBubble({String? path}) => path == null
    ? find.byType(ChatImageBubble).first
    : find.byWidgetPredicate(
        (Widget w) => w is ChatImageBubble && w.path == path,
      );

Future<void> _openViewer(WidgetTester tester, {String? path}) async {
  final Finder bubble = _imageBubble(path: path);
  for (var attempt = 0; attempt < 3; attempt++) {
    await tester.tap(bubble);
    await _idle(tester, frames: 12);
    if (find.byType(MediaViewer).evaluate().isNotEmpty) return;
  }
  fail('العارض مافتحش بعد ٣ دوسات على فقاعة الصورة');
}

/// ضغط مطول على فقاعة ميديا (مفيش نص في الفقاعة، فمفيش find.text).
Future<void> _menuOnBubble(WidgetTester tester, Finder bubble) async {
  await tester.longPress(bubble);
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3M|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugGalleryPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
    MediaCache.debugStorage = _FakeStorage();
    MediaCache.debugDir = Directory.systemTemp.createTempSync('media-audit');
    AppSettings.instance.imageOriginalQuality.value = true;
  });

  tearDown(() {
    MediaService.debugGalleryPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
    MediaCache.debugStorage = null;
    MediaCache.debugDir = null;
    AppSettings.instance.imageOriginalQuality.value = false;
  });

  testWidgets('إرسال صورة من المعرض: رفع + رسالة صورة', (tester) async {
    final repo = await _openChat(tester);
    final uploaded = _stubUpload();
    MediaService.debugGalleryPicker = () async => _fakeImage('photo.png');

    await _chips(tester);
    await tester.tap(find.text('الصور ومقاطع الفيديو'));
    await _idle(tester);
    await _sendFromPreview(tester);

    expect(uploaded, <String>['photo.png'], reason: 'الصورة ماترفعتش');
    expect(repo.sent, hasLength(1), reason: 'مفيش رسالة اتبعتت');
    expect(repo.sent.single.isImage, isTrue);
    expect(repo.sent.single.metadata?['path'],
        'chat-media/chat-1/me/photo.png');
    _verdict('صورة من المعرض', 'شغال', 'رفع + sendMessage بصورة');
  });

  testWidgets('إرسال فيديو من المعرض: رفع + رسالة فيديو وفقاعة فيديو',
      (tester) async {
    final repo = await _openChat(tester);
    final uploaded = _stubUpload();
    MediaService.debugGalleryPicker = () async => _fakeVideo('clip.mp4');

    await _chips(tester);
    await tester.tap(find.text('الصور ومقاطع الفيديو'));
    await _idle(tester);
    await _sendFromPreview(tester);

    expect(uploaded, <String>['clip.mp4'], reason: 'الفيديو ماترفعتش');
    expect(repo.sent.single.isVideo, isTrue,
        reason: 'الرسالة مش متعرفة كفيديو');
    expect(find.byType(VideoBubble), findsOneWidget,
        reason: 'مفيش فقاعة فيديو في الشات');
    _verdict('فيديو من المعرض', 'شغال', 'رفع + فقاعة فيديو');
  });

  testWidgets('كاميرا: صورة بتتصور وتتبعت', (tester) async {
    final repo = await _openChat(tester);
    final uploaded = _stubUpload();
    var askedVideo = true;
    MediaService.debugCameraPicker = ({required bool video}) async {
      askedVideo = video;
      return _fakeImage('cam.png');
    };

    await _chips(tester);
    await tester.tap(find.text('الكاميرا'));
    await _idle(tester);
    await tester.tap(find.text('صورة'));
    await _idle(tester);
    await _sendFromPreview(tester);

    expect(askedVideo, isFalse, reason: 'اختيار «صورة» فتح كاميرا الفيديو');
    expect(uploaded, <String>['cam.png']);
    expect(repo.sent.single.isImage, isTrue);
    _verdict('كاميرا صورة', 'شغال', 'كاميرا صورة + رفع + إرسال');
  });

  testWidgets('كاميرا: فيديو بيتصور ويتبعت', (tester) async {
    final repo = await _openChat(tester);
    final uploaded = _stubUpload();
    var askedVideo = false;
    MediaService.debugCameraPicker = ({required bool video}) async {
      askedVideo = video;
      return _fakeVideo('cam.mp4');
    };

    await _chips(tester);
    await tester.tap(find.text('الكاميرا'));
    await _idle(tester);
    await tester.tap(find.text('فيديو'));
    await _idle(tester);
    await _sendFromPreview(tester);

    expect(askedVideo, isTrue, reason: 'اختيار «فيديو» مافتحش كاميرا الفيديو');
    expect(uploaded, <String>['cam.mp4']);
    expect(repo.sent.single.isVideo, isTrue);
    _verdict('كاميرا فيديو', 'شغال', 'كاميرا فيديو + رفع + إرسال');
  });

  testWidgets('استقبال واستعراض: صورة واردة تفتح في العارض', (tester) async {
    await _openChat(tester, messages: <ChatMessage>[
      _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
    ]);
    await _openViewer(tester);
    expect(find.byType(MediaViewer), findsOneWidget,
        reason: 'الدوس على صورة واردة مافتحش العارض');
    // عنصر واحد = مفيش عداد (زي واتساب)، بس اسم المرسل بيبان.
    expect(find.text('سارة'), findsWidgets,
        reason: 'العارض مش بيقول مين باعت الصورة');
    await tester.tap(find.byTooltip('رجوع').first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(MediaViewer), findsNothing, reason: 'العارض ماقفلش');
    _verdict('استعراض صورة واردة', 'شغال', 'العارض فتح واسم المرسل ظاهر وقفل بـ«رجوع»');
  });

  testWidgets('عارض الوسائط: التنقل بين عنصرين', (tester) async {
    await _openChat(tester, messages: <ChatMessage>[
      _media(id: 'm1', seq: 1, path: 'u/friend/a.png', name: 'a.png'),
      _media(id: 'm2', seq: 2, path: 'u/friend/b.png', name: 'b.png'),
    ]);
    // بنفتح على الصورة الأولى بالتحديد، عشان العداد يبقى ١ من ٢.
    await _openViewer(tester, path: 'u/friend/a.png');
    expect(find.byType(MediaViewer), findsOneWidget);
    expect(find.text('١ من ٢'), findsOneWidget,
        reason: 'عداد العارض مش بيقول ١ من ٢');
    await tester.tap(find.byTooltip('التالي'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('٢ من ٢'), findsOneWidget,
        reason: '«التالي» ماغيّرش العنصر المعروض');
    expect(find.byTooltip('السابق'), findsOneWidget,
        reason: '«السابق» ماظهرش بعد ما بقينا على التاني');
    _verdict('تنقل في العارض', 'شغال', '١ من ٢ ← ٢ من ٢ بـ«التالي»');
  });

  testWidgets('عارض الوسائط: رد على الصورة من جواه', (tester) async {
    await _openChat(tester, messages: <ChatMessage>[
      _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
    ]);
    await _openViewer(tester);
    expect(find.byType(MediaViewer), findsOneWidget);
    await tester.tap(find.text('رد'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(MediaViewer), findsNothing,
        reason: '«رد» ماقفلش العارض');
    // بانر الرد في الكومبوزر بطاقة «اسم المرسل + نص الرسالة» زي واتساب،
    // مش جملة «رد على فلان». العلامة اللي بتتأكد منها هي زرار إلغاء الرد.
    expect(find.byTooltip('إلغاء الرد'), findsOneWidget,
        reason: 'بانر الرد ماظهرش في الشات بعد الرد من العارض');
    _verdict('رد من العارض', 'شغال', 'العارض قفل + بانر رد');
  });

  testWidgets('عارض الوسائط: تفاعل على الصورة', (tester) async {
    final repo = await _openChat(tester, messages: <ChatMessage>[
      _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
    ]);
    await _openViewer(tester);
    await tester.tap(find.byTooltip('تفاعل'));
    await _idle(tester);
    await tester.tap(find.text('❤️').last);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(repo.calls.where((c) => c.startsWith('toggleReaction:m1')),
        isNotEmpty,
        reason: '«تفاعل» في العارض ماناداش toggleReaction');
    _verdict('تفاعل من العارض', 'شغال', 'toggleReaction:m1');
  });

  testWidgets('عارض الوسائط: حذف الصورة من جواه', (tester) async {
    final repo = await _openChat(tester, messages: <ChatMessage>[
      _media(
        path: 'u/me/photo-1.png',
        name: 'photo-1.png',
        senderId: 'me',
      ),
    ]);
    await _openViewer(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await _idle(tester);
    expect(find.text('حذف'), findsWidgets,
        reason: 'بند الحذف مش في قائمة العارض');
    await tester.tap(find.text('حذف').last);
    await _idle(tester);
    // دايلوج الحذف بيختار «حذف عندي» ولا «حذف للجميع» — مفيش زرار اسمه
    // «حذف» لوحده جواه.
    await confirmDeleteDialog(tester);
    await tester.pump(const Duration(seconds: 7));
    await _idle(tester);
    expect(
      repo.calls.where(
          (c) => c == 'deleteMessage:m1' || c.startsWith('deleteMyMessages')),
      isNotEmpty,
      reason: 'الحذف من العارض ماناداش أي حذف',
    );
    _verdict('حذف من العارض', 'شغال',
        repo.calls.firstWhere((c) => c.startsWith('delete')).toString());
  });

  testWidgets('عارض الوسائط: الحفظ في الجهاز', (tester) async {
    await _openChat(tester, messages: <ChatMessage>[
      _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
    ]);
    await _openViewer(tester);
    expect(find.byTooltip('تحميل'), findsOneWidget,
        reason: 'زرار التحميل مش في العارض');
    await tester.tap(find.byTooltip('تحميل'));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // في التست مفيش معرض جهاز ولا كاش للملف، فالمتوقع رسالة واضحة للمستخدم
    // (مش صمت). الحفظ الفعلي بيتأكد على الجهاز.
    final bool told = find.textContaining('مش قادر').evaluate().isNotEmpty;
    // ignore: avoid_print
    print('A3M|حفظ في الجهاز|INFO|toast=$told');
    expect(find.byType(MediaViewer), findsOneWidget,
        reason: 'العارض اتقفل لوحده بعد التحميل');
    // الحكم هنا أمين: الزرار موجود وبيرد على المستخدم، لكن الحفظ نفسه
    // بيكتب في معرض الجهاز (بلجن) — مش مقيس في تست الواجهة.
    _verdict('حفظ في الجهاز', 'غير مقيس في التست',
        'زرار «تحميل» موجود وبيرد (toast=$told)؛ الكتابة في المعرض على الجهاز');
  });

  testWidgets('تحويل ميديا: نفس الملف، مفيش رفع تاني', (tester) async {
    final ChatSummary chat = directChat();
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[chat, directChat(id: 'chat-2')],
      messages: <String, List<ChatMessage>>{
        chat.id: <ChatMessage>[
          _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
        ],
      },
    );
    final List<String> uploaded = _stubUpload();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await _idle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _idle(tester);

    await _menuOnBubble(tester, _imageBubble());
    await tapMessageMenuLabel(tester, 'تحويل');
    await _idle(tester);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'سارة'));
    await _idle(tester);
    await tester.tap(find.text('حوّل (١)'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(repo.sent, hasLength(1), reason: 'التحويل مابعتش');
    expect(repo.sent.single.metadata?['path'], 'u/friend/photo-1.png',
        reason: 'التحويل عمل مسار جديد بدل ما يعيد استخدام الملف');
    expect(uploaded, isEmpty, reason: 'التحويل رفع الملف من تاني');
    _verdict('تحويل ميديا', 'شغال', 'نفس المسار + صفر رفع');
  });

  testWidgets('حذف ميديا من الشات: حذف عندي', (tester) async {
    final repo = await _openChat(tester, messages: <ChatMessage>[
      _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
    ]);
    await _menuOnBubble(tester, _imageBubble());
    await tapMessageMenuLabel(tester, 'حذف عندي');
    // البند بيفتح دايلوج التأكيد (حذف عندي/حذف للجميع) — من غير ما تختار
    // فيه مفيش حذف بيوصل للسيرفر.
    await confirmDeleteDialog(tester);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pump(const Duration(seconds: 7));
    await _idle(tester);
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1,
        reason: 'حذف الصورة عندي ماناداش السيرفر');
    _verdict('حذف ميديا', 'شغال', 'deleteMyMessages:1');
  });

  testWidgets('تسجيل صوتي: الضغط المستمر بيفتح شريط التسجيل', (tester) async {
    await _openChat(tester);
    final Finder mic = find.byIcon(Icons.mic_rounded);
    expect(mic, findsWidgets, reason: 'زر المايك مش ظاهر');
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(mic.first),
    );
    await tester.pump(const Duration(milliseconds: 600));
    final bool recording = find.byIcon(Icons.fiber_manual_record)
            .evaluate()
            .isNotEmpty ||
        find.textContaining('جاري التسجيل').evaluate().isNotEmpty;
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));
    await _idle(tester);
    expect(recording, isTrue, reason: 'الضغط المستمر مافتحش شريط التسجيل');
    // الإرسال نفسه مش مقيس هنا: الشاشة بتبني المسجل بنفسها
    // (LazyRecordPackageAdapter) من غير نقطة حقن، وبلجن التسجيل مش موجود
    // في التست. الماكينة نفسها متغطية في test/voice_record_controller_test.dart.
    _verdict('تسجيل صوتي', 'شغال (جزئي)',
        'شريط التسجيل بيفتح؛ الإرسال مش مقيس في تست الواجهة');
  });

  testWidgets('توجيه من العارض: قائمة المحادثات وتتبعت للاختيار',
      (tester) async {
    final ChatSummary chat = directChat();
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[chat, directChat(id: 'chat-2')],
      messages: <String, List<ChatMessage>>{
        chat.id: <ChatMessage>[
          _media(path: 'u/friend/photo-1.png', name: 'photo-1.png'),
        ],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    ));
    await _idle(tester, frames: 15);
    await tester.pump(const Duration(seconds: 6));
    await _idle(tester, frames: 5);

    await _openViewer(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await _idle(tester, frames: 8);
    expect(find.text('تحويل'), findsWidgets,
        reason: 'مفيش بند «تحويل» في قائمة «خيارات» العارض');
    await tester.tap(find.text('تحويل').last);
    await _idle(tester, frames: 10);

    expect(find.text('تحويل لـ'), findsOneWidget,
        reason: 'قائمة اختيار المحادثة مافتحتش من العارض');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'سارة'));
    await _idle(tester, frames: 6);
    await tester.tap(find.text('حوّل (١)'));
    await _idle(tester, frames: 12);

    expect(repo.sent, hasLength(1), reason: 'التحويل من العارض مابعتش');
    expect(repo.sent.single.chatId, 'chat-2', reason: 'التحويل راح لغلط');
    expect(repo.sent.single.isForwarded, isTrue,
        reason: 'الرسالة المحوّلة من العارض مش متعلّمة كتحويل');
    expect(repo.sent.single.metadata?['path'], 'u/friend/photo-1.png',
        reason: 'التحويل عمل مسار جديد بدل ما يعيد استخدام الملف');
    _verdict('توجيه من العارض', 'شغال',
        'نفس مسار التحويل + isForwarded + صفر رفع');
  });

  testWidgets('ملصق من الشات: يتبعت كرسالة ملصق', (tester) async {
    final repo = await _openChat(tester);
    await tester.tap(find.byTooltip('ملصقات وإيموجي').first);
    await _idle(tester);
    final Finder tile = find.byKey(const ValueKey<String>('sticker_tile_s1'));
    if (tile.evaluate().isEmpty) {
      // الباكات المدمجة بتتحمّل من الأصول؛ لو مفيش ولا ملصق في البيئة دي
      // لازم الأداة تقول كده بصراحة بدل ما تعدّي.
      final int anySticker = find
          .byWidgetPredicate((Widget w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'))
          .evaluate()
          .length;
      expect(anySticker, greaterThan(0),
          reason: 'لوحة الملصقات فتحت من غير أي ملصق');
    }
    final Finder anyTile = find
        .byWidgetPredicate((Widget w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'))
        .first;
    await tester.tap(anyTile);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(repo.sent, hasLength(1), reason: 'الملصق مابعتش');
    expect(repo.sent.single.type, 'sticker',
        reason: 'الرسالة اللي اتبعتت مش ملصق');
    _verdict('ملصق من الشات', 'شغال', 'sendMessage نوع sticker');
  });
}
