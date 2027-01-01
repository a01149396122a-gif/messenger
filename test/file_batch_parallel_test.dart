// دفعة ملفات: لازم تترفع مع بعض، مش واحد ورا التاني.
//
// ده التست اللي بيثبت ادعاء «متوازي زي واتساب»: لو رجع التسلسل القديم،
// الرفع التاني مش هيبدأ غير بعد ما الأول يخلص، والتست هيفشل.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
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
    MediaService.debugGalleryMultiPicker = null;
    MediaService.debugUpload = null;
  });

  tearDown(() {
    MediaService.debugGalleryMultiPicker = null;
    MediaService.debugUpload = null;
  });

  testWidgets('دفعة ملفين: الرفعين بيبدأوا مع بعض', (tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
    MediaService.debugGalleryMultiPicker = () async => <PickedMedia>[
          PickedMedia(
            file: File('test/assets/exif/photo_plain.jpg'),
            name: 'أول.pdf',
            mime: 'application/pdf',
            size: 900 * 1024,
          ),
          PickedMedia(
            file: File('test/assets/exif/photo_plain.jpg'),
            name: 'تاني.pdf',
            mime: 'application/pdf',
            size: 900 * 1024,
          ),
        ];

    // كل رفع بيقف لحد ما نعدّي اللي قبله: لو الاتنين اشتغلوا مع بعض،
    // الثاني بيوصل لـ«بدأ» والاول لسه معلّق.
    final List<String> started = <String>[];
    final Completer<void> release = Completer<void>();
    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) async {
      started.add(media.name);
      await release.future;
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
    await _settle(tester);

    expect(started, <String>['أول.pdf', 'تاني.pdf'],
        reason: 'الاتنين بدأوا قبل ما أي واحد يخلص — رفع متوازي');

    // القفل القديم: محاولة إرسال نص أثناء الرفع كانت بتترد.
    release.complete();
    await _settle(tester);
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
