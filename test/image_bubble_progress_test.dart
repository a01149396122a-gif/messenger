// فقاعة الصورة وقت التحميل: نسبة حقيقية وشريط، مش سبينر. وحجم الملف بيبان
// في مربع «نزّل» عشان المستخدم يعرف بيعمل تنزيل لإيه.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auto_download_settings.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/manual_media_box.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _image(String id, int seq, {int size = 2500000}) => ChatMessage(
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
        'size': size,
        'width': 200,
        'height': 200,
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
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Future<void> _openChat(WidgetTester tester, List<ChatMessage> messages) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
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
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await _settle(tester);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // التحميل التلقائي مقفول: المربع بيستنى دوسة المستخدم، وبعد الدوس
    // بيمشي على نفس مسار التنزيل اللي بيعرض النسبة.
    AutoDownloadSettings.instance.resetForTest();
    await AutoDownloadSettings.instance
        .setNetworks(MediaKind.images, <MediaNetwork>{});
    MediaCache.debugResolver = (String path, String? bucketId) async => null;
  });

  tearDown(() {
    AutoDownloadSettings.instance.revision.value++;
    MediaCache.debugResolver = null;
  });

  testWidgets('التحميل التلقائي مفتوح: مفيش مربع «نزّل» على الصورة',
      (tester) async {
    // الطرف التاني للإصلاح: البوابة بقت للصور كمان، فلازم نتأكد إنها
    // مابتظهرش لما الإعداد مفتوح — الصورة بتنزل لوحدها زي الأول.
    await AutoDownloadSettings.instance.setNetworks(
        MediaKind.images, MediaNetwork.values.toSet());
    await _openChat(tester, <ChatMessage>[_image('i1', 1)]);
    // المربع ممكن يظهر لحظة كحاوية للنسبة أثناء التنزيل التلقائي، بس
    // مفيش زرار «نزّل» مستني دوسة: التنزيل بدأ لوحده.
    expect(find.text('نزّل'), findsNothing,
        reason: 'زرار «نزّل» ظهر والتحميل التلقائي مفتوح');
  });

  testWidgets('مربع «نزّل» بيقول النوع والحجم', (tester) async {
    await _openChat(tester, <ChatMessage>[_image('i1', 1)]);

    expect(find.text('صورة · ٢.٤ م.ب'), findsOneWidget,
        reason: 'المستخدم عارف بيعمل تنزيل لإيه قبل ما يدوس');
  });

  testWidgets('الدوس على «نزّل»: نسبة وشريط حقيقيين، وبعدها السبب لو فشل',
      (tester) async {
    await _openChat(tester, <ChatMessage>[_image('i1', 1)]);
    expect(find.text('نزّل'), findsOneWidget);
    expect(find.byType(ManualMediaBox), findsOneWidget);

    // من هنا التنزيل نفسه بنمسكه عشان نشوف حالة «بيتنزّل» قبل ما تخلص.
    final Completer<File?> hold = Completer<File?>();
    MediaCache.debugResolver = (String path, String? bucketId) => hold.future;

    await tester.tap(find.text('نزّل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));

    expect(find.byType(ManualMediaBox), findsOneWidget);
    expect(find.text('بننزّل… ${Ar.number(0)}٪'), findsOneWidget,
        reason: 'النسبة الحقيقية بدل السبينر');
    expect(find.byType(LinearProgressIndicator), findsOneWidget,
        reason: 'شريط التقدم جوه المربع');
    expect(find.text('نزّل'), findsNothing,
        reason: 'مفيش دوسة وسط تنزيل شغّال');

    hold.complete(null);
    await _settle(tester);
    await tester.pump(const Duration(milliseconds: 200));
    await _settle(tester);

    expect(find.text(mediaFailureText(VideoFailureReason.offline)),
        findsOneWidget,
        reason: 'الفشل بيقول سببه، والزرار بيرجّع المحاولة');
    expect(find.text('حاول تاني'), findsOneWidget);
  });
}
