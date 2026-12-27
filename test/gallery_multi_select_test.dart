import 'dart:convert';
import 'dart:typed_data';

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

/// اختيار متعدد من المعرض: ٣ صور في اختيار واحد = ٣ رسايل، مش أول واحدة بس.
///
/// قبل الإصلاح: `pickGalleryMedia()` كانت بتنادي `pickMedia()` (ملف واحد)،
/// فالمستخدم ما كانش قادر يعلّم على أكتر من صورة، ولو رجعت أكتر من واحدة
/// كان الإرسال بيمشي على أول عنصر.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugGalleryPicker = null;
    MediaService.debugGalleryMultiPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
    MediaService.debugCompress = null;
  });

  tearDown(() {
    MediaService.debugGalleryPicker = null;
    MediaService.debugGalleryMultiPicker = null;
    MediaService.debugCameraPicker = null;
    MediaService.debugUpload = null;
    MediaService.debugCompress = null;
  });

  final Uint8List pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  PickedMedia photo(String name) => PickedMedia.fromBytes(
        bytes: pngBytes,
        name: name,
        mime: 'image/png',
        isImage: true,
        // ٨٠٠×٦٠٠: أصغر من حد الضغط، فمسار الإرسال ما بيحاولش يشغّل
        // إنكودر النظام (مش موجود في flutter test).
        width: 800,
        height: 600,
      );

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

  Future<FakeRepository> openChat(WidgetTester tester, Size size) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    tester.view.physicalSize = size;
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
        permissionService: PermissionService(gateway: const _Granted()),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
    return repo;
  }

  testWidgets('اختيار ٣ صور من المعرض بيبعت ٣ رسايل', (tester) async {
    final repo = await openChat(tester, const Size(412, 915));
    final uploaded = stubUpload();
    MediaService.debugGalleryMultiPicker = () async => <PickedMedia>[
          photo('a.png'),
          photo('b.png'),
          photo('c.png'),
        ];

    await tester.tap(find.byTooltip('مرفقات').first);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('attach-gallery')));
    await settle(tester);

    // معاينة واحدة فيها الدفعة كلها، وتعليق واحد.
    expect(find.text('٣ عناصر'), findsOneWidget,
        reason: 'معاينة الدفعة لازم تعرض عدد العناصر المختارة');
    await tester.tap(find.byTooltip('إرسال'));
    await settle(tester);

    expect(uploaded, <String>['a.png', 'b.png', 'c.png'],
        reason: 'كل عنصر اتاخد من المعرض لازم يترفع');
    expect(repo.sent, hasLength(3),
        reason: 'الإرسال لازم يمشي على كل العناصر مش أول واحد');
    expect(
      repo.sent.map((ChatMessage m) => m.content).toList(),
      <String>['صورة', 'صورة', 'صورة'],
    );
  });

  testWidgets('اختيار صورة واحدة لسه بيمشي على مسارها القديم', (tester) async {
    final repo = await openChat(tester, const Size(412, 915));
    final uploaded = stubUpload();
    MediaService.debugGalleryMultiPicker =
        () async => <PickedMedia>[photo('one.png')];

    await tester.tap(find.byTooltip('مرفقات').first);
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('attach-gallery')));
    await settle(tester);

    // صورة واحدة: نفس شاشة المعاينة القديمة (اسم الملف مش «١ عناصر»).
    expect(find.text('one.png'), findsOneWidget);
    await tester.tap(find.byTooltip('إرسال'));
    await settle(tester);

    expect(uploaded, <String>['one.png']);
    expect(repo.sent, hasLength(1));
  });
}

/// pumpAndSettle مش بيرجع في شاشة المعاينة (مؤشر/كيرسور بيلف)، فبنمشي
/// عدد فريمات محدد بدل ما نستنى استقرار مش جاي.
Future<void> settle(WidgetTester tester, [int frames = 25]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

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
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}
