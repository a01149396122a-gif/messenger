// لقطة «قبل/بعد» لإرسال الملفات: الفقاعة الفورية وحلقة النسبة.
//
// بيتشغل بـ:
//   flutter test test/file_send_pending_shot_test.dart --update-goldens
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

File get _uiFont => File('/tmp/fonts/Almarai-Regular.ttf');
File get _uiFontBold => File('/tmp/fonts/Almarai-Bold.ttf');

Future<void> _loadFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  if (!_uiFont.existsSync()) return;
  for (final family in <String>['Roboto', 'Almarai', 'FlutterTest']) {
    final loader = FontLoader(family);
    loader.addFont(
      Future<ByteData>.value(ByteData.view(_uiFont.readAsBytesSync().buffer)),
    );
    if (_uiFontBold.existsSync()) {
      loader.addFont(
        Future<ByteData>.value(
          ByteData.view(_uiFontBold.readAsBytesSync().buffer),
        ),
      );
    }
    await loader.load();
  }
}

ThemeData _theme() {
  final base = AppTheme.dark();
  return base.copyWith(textTheme: base.textTheme.apply(fontFamily: 'Almarai'));
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Almarai'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettings.instance.imageOriginalQuality.value = false;
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
  });

  tearDown(() {
    MediaService.debugGalleryPicker = null;
    MediaService.debugUpload = null;
  });

  testWidgets('لقطة: فقاعة الملف وهي بتترفع', (tester) async {
    await _loadFonts();
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    MediaService.debugGalleryPicker = () async => PickedMedia(
          file: File('test/assets/exif/photo_plain.jpg'),
          name: 'عقد الإيجار.pdf',
          mime: 'application/pdf',
          size: 2 * 1024 * 1024,
        );
    // رفع بيقف في النص: الفقاعة بتفضل ظاهرة بالنسبة.
    final Completer<String> never = Completer<String>();
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) =>
        never.future;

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
    // ورقة المرفقات بقت بتسمّي النوع زي واتساب («الصور ومقاطع الفيديو»)
    // بدل «المعرض».
    await tester.tap(find.text('الصور ومقاطع الفيديو'));
    await _settle(tester);
    await tester.tap(find.byTooltip('إرسال'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    await expectLater(
      find.byType(ChatScreen),
      matchesGoldenFile('goldens/file_send_pending.png'),
    );
  });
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
  Future<bool?> isIgnoringBatteryOptimizations() async => true;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}
