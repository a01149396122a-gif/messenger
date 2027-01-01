import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/video_backfill.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

/// الرسالة ممكن توصل للواجهة ناقصة (كاش قديم أو بث ناقص) والصف في الداتابيز
/// سليم. الفقاعة لازم تجيب المسار من الصف بدل ما تقول «جرّب تاني».
void main() {
  // مصغرة الفيديو بتتعمل من الفيديو نفسه، يعني تنزيل: الاختبار ده بيشتغل
  // بإعداد «الفيديو» مفعّل (زي المستخدم اللي فعّله بنفسه).
  setUp(() async {
    AutoDownloadSettings.instance.resetForTest();
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.video, const <MediaNetwork>{...MediaNetwork.values});
  });

  ChatMessage videoMessage({
    required String id,
    Map<String, dynamic>? metadata,
  }) =>
      ChatMessage(
        id: id,
        chatId: 'c1',
        seq: 1,
        senderId: 'u1',
        content: 'qa-status-4s.mp4',
        type: 'video',
        metadata: metadata,
        createdAt: DateTime(2026, 1, 1),
      );

  Future<void> pumpBubble(
    WidgetTester tester,
    ChatMessage message, {
    Future<ChatMessage?> Function()? resolve,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Center(
            child: VideoBubble(message: message, resolveMessage: resolve),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('رسالة ناقصة: الفقاعة بتقرا الصف وبتعرض الفيديو', (tester) async {
    var asked = 0;
    await pumpBubble(
      tester,
      videoMessage(id: 'm1'),
      resolve: () async {
        asked++;
        return videoMessage(
          id: 'm1',
          metadata: <String, dynamic>{'path': 'chat/c1/u1/v.mp4'},
        );
      },
    );
    await tester.pump();

    expect(asked, greaterThan(0), reason: 'لازم تسأل الداتابيز');
    expect(find.text('جرّب تاني'), findsNothing);
    // من غير مصغرة: بديل نظيف (شغّل + المدة)، مش مربع أسود ولا حالة فشل.
    expect(find.byIcon(Icons.play_arrow_rounded), findsWidgets);
  });

  testWidgets('رسالة كاملة (مسار + مصغرة): مفيش نداء للداتابيز', (tester) async {
    var asked = 0;
    await pumpBubble(
      tester,
      videoMessage(
        id: 'm2',
        metadata: <String, dynamic>{
          'path': 'chat/c1/u1/v.mp4',
          'thumb': 'chat/c1/u1/t.jpg',
          'duration_ms': 4000,
        },
      ),
      resolve: () async {
        asked++;
        return null;
      },
    );
    await tester.pump();

    expect(asked, 0);
    expect(find.text('جرّب تاني'), findsNothing);
  });

  testWidgets('مسار موجود ومصغرة ناقصة: بيسأل الداتابيز مرة واحدة بس',
      (tester) async {
    var asked = 0;
    await pumpBubble(
      tester,
      videoMessage(
        id: 'm3',
        metadata: <String, dynamic>{'path': 'chat/c1/u1/v.mp4'},
      ),
      resolve: () async {
        asked++;
        return videoMessage(
          id: 'm3',
          metadata: <String, dynamic>{
            'path': 'chat/c1/u1/v.mp4',
            'thumb': 'chat/c1/u1/t.jpg',
            'duration_ms': 5000,
          },
        );
      },
    );
    await tester.pump();
    await tester.pump();

    expect(asked, 1, reason: 'نداء واحد لكل فقاعة، مش لكل إطار');
  });

  testWidgets('مؤشر تحميل من أول لحظة لحد ما المصغرة/المدة توصل',
      (tester) async {
    final completer = Completer<VideoBackfill?>();
    VideoBackfillService.instance.debugReset();
    VideoBackfillService.instance.debugLoader =
        (String path, int size) => completer.future;
    addTearDown(() {
      VideoBackfillService.instance.debugLoader = null;
      VideoBackfillService.instance.debugReset();
    });

    await pumpBubble(
      tester,
      videoMessage(
        id: 'm4',
        metadata: <String, dynamic>{'path': 'chat/c1/u1/v4.mp4'},
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(const VideoBackfill(duration: Duration(seconds: 3)));
    // الطابور في الخدمة بيضيف hops للـmicrotasks، فنسيبها تخلص الأول.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('٠:٠٣'), findsOneWidget);
  });

  testWidgets('مسار بمصغرة: المؤشر ظاهر والصورة لسه بتتحمّل', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Center(
            child: VideoBubble(
              message: videoMessage(
                id: 'm5',
                metadata: <String, dynamic>{
                  'path': 'chat/c1/u1/v5.mp4',
                  'thumb': 'chat/c1/u1/thumb_5.jpg',
                  'duration_ms': 5000,
                },
              ),
            ),
          ),
        ),
      ),
    );
    // المسار التاني: المصغرة موجودة كمسار بس الصورة نفسها لسه بتتحمّل،
    // فالـplaceholder لازم يبقى فيه مؤشر بدل مستطيل مسطّح.
    final image = find.byType(CachedMediaImage);
    expect(image, findsOneWidget);
    final placeholder = tester.widget<CachedMediaImage>(image).placeholder;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: Center(child: placeholder)),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('تشغيل الفيديو: الفريم بيفضل مكانه ودايرة تحميل فوقه',
      (tester) async {
    await pumpBubble(
      tester,
      videoMessage(
        id: 'm6',
        metadata: <String, dynamic>{
          'path': 'chat/c1/u1/v6.mp4',
          'thumb': 'chat/c1/u1/thumb_6.jpg',
          'duration_ms': 5000,
        },
      ),
    );
    await tester.tap(find.byType(VideoBubble));
    await tester.pump();
    // النص القديم («بنجهّز الفيديو…») مش المفروض يظهر تاني.
    expect(find.text('بنجهّز الفيديو…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });
}
