// الصور المتحركة (GIF): بتتبعت زي ما هي (الضغط بيحوّلها صورة ساكنة)،
// وبتتعرض في الشات بشارة «GIF» زي واتساب.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// أصغر GIF ممكن (١×١، إطار واحد) — البايتات المهمة إنها تبدأ بـGIF8.
final Uint8List _gifBytes = base64Decode(
  'R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7',
);

final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

ChatMessage _image(String id, int seq, {bool animated = false}) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'صورة',
      type: 'image',
      createdAt: DateTime(2026, 12, 24, 10),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/p.jpg',
        'name': 'p.jpg',
        'mime': 'image/jpeg',
        'size': 2048,
        'width': 200,
        'height': 200,
        if (animated) 'animated': true,
      },
    );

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
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
  });
  tearDown(() {
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
  });

  test('الصورة المتحركة بتتعلم في الميتاداتا', () {
    final PickedMedia gif = PickedMedia.fromBytes(
      bytes: _gifBytes,
      name: 'x.gif',
      mime: 'image/jpeg',
      isImage: true,
      animated: true,
    );
    expect(gif.toMetadata('p')['animated'], isTrue);
    final PickedMedia still = PickedMedia.fromBytes(
      bytes: _pngBytes,
      name: 'x.png',
      mime: 'image/png',
      isImage: true,
    );
    expect(still.toMetadata('p').containsKey('animated'), isFalse,
        reason: 'الصورة الساكنة مش متحركة');
  });

  testWidgets('الصورة المتحركة عليها شارة GIF والساكنة لأ', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          _image('g1', 1, animated: true),
          _image('p1', 2),
        ],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(ChatScreen(repository: repo, me: repo.me, chat: directChat())),
    );
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);

    expect(find.text('GIF'), findsOneWidget,
        reason: 'شارة واحدة للصورة المتحركة بس');
  });

  testWidgets('GIF من المعرض بيتسجل متحرك (الضغط مش بيلمسه)', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    MediaService.debugGalleryPicker = () async => PickedMedia.fromBytes(
          bytes: _gifBytes,
          name: 'funny.gif',
          // النوع هنا مش موضوع الاختبار: بنجرّب مسار المتحرك مش النوع.
          mime: 'image/jpeg',
          isImage: true,
          animated: true,
        );
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) async =>
        'chat-media/$chatId/$uid/${media.name}';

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
    // شيت المرفقات بقى شبكة أيقونات من غير نص («المعرض» اتشال في التصميم
    // الجديد)، فبندوس على أيقونة المعرض نفسها.
    await tester.tap(find.byIcon(Icons.photo_library_rounded).first);
    await _settle(tester);
    expect(find.byTooltip('إرسال'), findsOneWidget);
    await tester.tap(find.byTooltip('إرسال'));
    // فقاعة الصورة بتعمل شيمر في الاختبار، فبنقدّم الوقت يدويًا.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final ChatMessage sent = repo.sent.single;
    expect(sent.metadata?['animated'], isTrue,
        reason: 'الضغط بيدي PickedMedia جديد، ولو شغّلناه على GIF الحركة تضيع');
    expect(sent.isImage, isTrue);
    expect(find.text('GIF'), findsWidgets, reason: 'الرسالة المبعوتة عليها شارة');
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
  @override
  Future<bool> openAutostartSettings() async => false;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}
