// فيديو واتساب في الشات: الفقاعة، المدة، المصغّرة، والتشغيل — على مقاس ٤١٢.
//
// الاختبارات دي بتقيس الفقاعة نفسها (مش الموديل): الشارة اللي بيشوفها
// المستخدم، المصغّرة الحقيقية، البديل لما المصغّرة تفشل، والضغط اللي بيبدأ
// التشغيل. تشغيل الـcontroller نفسه محتاج بلجن مش موجود في الاختبار، فالمقاس
// هنا هو اللي بيتشغّل: الفقاعة والشارة والضغطة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _video({
  String id = 'v1',
  int seq = 2,
  int durationMs = 65000,
  String? thumb = 'chat-media/chat-1/me/thumb.jpg',
  Map<String, dynamic>? extra,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: 'friend',
      content: 'clip.mp4',
      type: 'file',
      createdAt: DateTime(2026, 12, 24, 9, 15),
      metadata: <String, dynamic>{
        'path': 'chat-media/chat-1/me/clip.mp4',
        'name': 'clip.mp4',
        'mime': 'video/mp4',
        'size': 2400000,
        if (thumb != null) 'thumb': thumb,
        if (durationMs > 0) 'duration_ms': durationMs,
        ...?extra,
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

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  // المشغّل المشترك singleton: حالته بتفضل بين التستات لو ما اتصفّرتش.
  tearDown(() {
    VideoPlayback.instance.stopAll();
    VideoPlayback.instance.expanded.value = null;
  });

  testWidgets('الفقاعة بتعرض المدة والمصغّرة وزرار التشغيل', (tester) async {
    await tester.pumpWidget(_app(
      Scaffold(
        body: Center(
          child: VideoBubble(message: _video(), maxWidth: 220),
        ),
      ),
    ));
    await _settle(tester);

    expect(find.text('١:٠٥'), findsOneWidget,
        reason: 'مدة الفيديو (٦٥ ثانية) لازم تبان على الفقاعة');
    expect(find.byIcon(Icons.play_arrow_rounded), findsWidgets,
        reason: 'زرار التشغيل');
    // المصغّرة بتتحمّل من مسارها؛ الشكل وقت التحميل لازم يبقى مربع مش فاضي.
    final Size bubble = tester.getSize(find.byType(VideoBubble));
    expect(bubble.width, 220);
    expect(bubble.height, closeTo(220 * 9 / 16, 0.5),
        reason: 'الفقاعة ١٦:٩ زي واتساب');
  });

  testWidgets('من غير مصغّرة: بديل فيه شارة تشغيل ومدة مش مربع فاضي',
      (tester) async {
    await tester.pumpWidget(_app(
      Scaffold(
        body: Center(
          child: VideoBubble(message: _video(thumb: null), maxWidth: 220),
        ),
      ),
    ));
    await _settle(tester);

    expect(find.text('١:٠٥'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsWidgets,
        reason: 'بدج التشغيل موجود حتى من غير مصغّرة');
  });

  testWidgets('فيديو اتشال لتوفير المساحة: رسالة واضحة مش فقاعة ميتة',
      (tester) async {
    await tester.pumpWidget(_app(
      Scaffold(
        body: Center(
          child: VideoBubble(
            message: _video(extra: <String, dynamic>{'media_expired': true}),
            maxWidth: 220,
          ),
        ),
      ),
    ));
    await _settle(tester);
    expect(find.text('الفيديو ده اتشال لتوفير المساحة'), findsOneWidget);
  });

  testWidgets('الضغط على الفقاعة بيبدأ تشغيل الفيديو ده', (tester) async {
    VideoPlayback.instance.active.value = null;
    addTearDown(() => VideoPlayback.instance.active.value = null);
    await tester.pumpWidget(_app(
      Scaffold(
        body: Center(
          child: VideoBubble(message: _video(id: 'v-tap'), maxWidth: 220),
        ),
      ),
    ));
    await _settle(tester);

    await tester.tap(find.byType(VideoBubble));
    await _settle(tester);
    expect(VideoPlayback.instance.active.value, 'v-tap',
        reason: 'الضغط بيقول للمشغل يشتغل على الرسالة دي');
  });

  testWidgets('الفقاعة بتتشال من الشجرة وهي شغّالة: مفيش استثناء', (tester) async {
    // المراجع الخارجي قال إن فيه setState أثناء dispose في الفقاعة. الحارس
    // `if (mounted)` موجود في `_onActiveChanged`، فالاختبار ده بيثبت السلوك
    // اللي المستخدم بيشوفه: الفقاعة تخرج من الشجرة (سكرول أو قفل الشات)
    // والمشغّل المشترك يتصفّر، ومن غير استثناء.
    await tester.pumpWidget(_app(
      Scaffold(
        body: Center(
          child: VideoBubble(message: _video(), maxWidth: 220),
        ),
      ),
    ));
    await _settle(tester);

    // المستخدم دوس تشغيل على الفيديو ده.
    VideoPlayback.instance.active.value = 'v1';
    await _settle(tester);

    // الفقاعة خرجت من الشجرة.
    await tester.pumpWidget(_app(const SizedBox.shrink()));
    await _settle(tester);

    expect(tester.takeException(), isNull,
        reason: 'خروج الفقاعة أثناء التشغيل رمى استثناء (setState بعد dispose؟)');
    expect(VideoPlayback.instance.active.value, isNull,
        reason: 'المشغّل المشترك لازم يتصفّر لما الفقاعة تخرج');
  });

  testWidgets('فقاعتين: واحدة تخرج والتانية لسه على الشاشة', (tester) async {
    Widget two(String first) => _app(
          Scaffold(
            body: Column(
              children: <Widget>[
                if (first.isNotEmpty)
                  VideoBubble(
                      key: const ValueKey<String>('a'),
                      message: _video(id: first),
                      maxWidth: 200),
                VideoBubble(
                    key: const ValueKey<String>('b'),
                    message: _video(id: 'v2'),
                    maxWidth: 200),
              ],
            ),
          ),
        );

    await tester.pumpWidget(two('v1'));
    await _settle(tester);
    VideoPlayback.instance.active.value = 'v1';
    await _settle(tester);
    // الأولى تخرج والتانية لسه مركّبة: إشعار المشغّل المشترك بيوصل لها.
    await tester.pumpWidget(two(''));
    await _settle(tester);
    expect(tester.takeException(), isNull,
        reason: 'إشعار المشغّل المشترك أثناء خروج فقاعة رمى استثناء');
  });

  testWidgets('SHOT فيديو ٤١٢: الفقاعة بمصغّرة ومن غيرها', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(
      backgroundColor: const Color(0xFF0B141A),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              VideoBubble(message: _video(), maxWidth: 220),
              const SizedBox(height: 16),
              VideoBubble(message: _video(id: 'v2', thumb: null), maxWidth: 220),
            ],
          ),
        ),
      ),
    )));
    await _settle(tester);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('shots/video/wa_video_412.png'),
    );
  });
}
