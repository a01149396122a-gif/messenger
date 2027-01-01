import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/gif_service.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// حارس: إرسال GIF بيطلع فقاعة **قبل** ما التنزيل يخلص.
///
/// قبل الإصلاح `_sendGif` كان بيستنى تنزيل الـGIF كامل من Giphy (اتقاس:
/// ٦.٩ ثانية لحد ما الـinsert رجع) قبل ما يعمل أي فقاعة — فالمستخدم كان
/// شايف فراغ ~١٠ ثواني. دلوقتي الفقاعة بتظهر بمعاينة Giphy فورًا، والتنزيل
/// والرفع في الخلفية.
///
/// flutter test test/gif_bubble_first_test.dart

class _FakeGifService extends GifService {
  _FakeGifService() : super.forTest();

  static const String previewUrl = 'https://media.giphy.example/preview.gif';

  /// التنزيل بيتقفل عليه هنا: التست بيحلّه بإرادته عشان يثبت إن الفقاعة
  /// ظهرت **وهو لسه معلّق**.
  final Completer<List<int>> downloadGate = Completer<List<int>>();

  @override
  Future<List<GifItem>> load({
    String query = '',
    int offset = 0,
    int limit = 24,
  }) async =>
      <GifItem>[
        const GifItem(
          id: 'g1',
          title: 'gif',
          previewUrl: previewUrl,
          fullUrl: 'https://media.giphy.example/full.gif',
          width: 200,
          height: 200,
        ),
      ];

  @override
  Future<List<int>> download(GifItem gif) => downloadGate.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final Uint8List pngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaService.debugUpload = null;
  });

  tearDown(() {
    MediaService.debugUpload = null;
  });

  testWidgets('الفقاعة بتظهر قبل ما تنزيل الـGIF يخلص',
      (WidgetTester tester) async {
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

    // الخدمة الوهمية بتحل مكان الـsingleton، والأصل بيرجع في الآخر.
    final GifService original = GifService.instance;
    final _FakeGifService fake = _FakeGifService();
    GifService.instance = fake;
    addTearDown(() => GifService.instance = original);

    MediaService.debugUpload = ({
      required String chatId,
      required String uid,
      required PickedMedia media,
    }) async =>
        'chat-media/$chatId/$uid/${media.name}';

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    // سنيك-بار «مفيش نت» وتلميح التسجيل بيقعدوا فوق الكومبوزر.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }

    // لوحة الملصقات ← تاب الـGIF ← أول GIF.
    await tester.tap(find.byTooltip('ملصقات وإيموجي').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('sticker_tab_gif')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('gif-tile-g1')));
    // لوحة الـGIF بتقفل بأنيميشن، **وبلاطة الـGIF نفسها بتحمّل نفس رابط
    // المعاينة** (`gif_panel.dart:206-208`). القياس قبل ما اللوحة تقفل
    // بيلاقي اتنين: البلاطة اللي لسه بتختفي، والفقاعة. بنستنى القفل.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey<String>('gif-tile-g1')), findsNothing,
        reason: 'لوحة الـGIF لازم تكون اتقفلت قبل ما نعدّ المعاينات');

    final Finder preview = find.byWidgetPredicate(
      (Widget widget) =>
          widget is Image &&
          widget.image is NetworkImage &&
          (widget.image as NetworkImage).url == _FakeGifService.previewUrl,
    );

    // ١) الفقاعة ظاهرة بمعاينة Giphy، والتنزيل **لسه معلّق**.
    expect(fake.downloadGate.isCompleted, isFalse,
        reason: 'التنزيل لازم يفضل معلّق لحد ما التست يحلّه');
    expect(preview, findsOneWidget,
        reason: 'الفقاعة لازم تظهر بمعاينة Giphy قبل التنزيل');

    // ٢) التنزيل خلص → الفقاعة بتبدّل للنسخة الحقيقية (المرفوعة).
    fake.downloadGate.complete(pngBytes);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(preview, findsNothing,
        reason: 'بعد التنزيل مفيش معاينة بعيدة — الفقاعة بقت الملف الحقيقي');
  });
}
