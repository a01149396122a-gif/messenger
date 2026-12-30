@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';
import 'record_channel_mock.dart';
import 'shot_precache.dart';

/// لقطات حركة على الشاشات الحقيقية: قايمة المحادثات → المحادثة، والشيت
/// والحوار على محتوى حقيقي (نفس بيانات الموك-أب).
///
/// بيتشغل بـ: flutter test test/motion_real_shots_test.dart --update-goldens
/// واللقطات بتتجمع GIF بـffmpeg.

/// وقت ثابت لكل اللقطات: «الآن» كان بيتغيّر كل دقيقة، فسطر وقت آخر
/// رسالة في القايمة كان بيختلف عن الصورة المرجعية حتى على نفس الجهاز.
final DateTime _fixedTime = DateTime(2026, 12, 20, 10, 30);

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

Future<void> _loadFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(
        ByteData.view(iconFile.readAsBytesSync().buffer),
      ));
    await icons.load();
  }

  final naskhFile = File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  final naskhBytes = naskhFile.existsSync()
      ? ByteData.view(naskhFile.readAsBytesSync().buffer)
      : null;

  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (naskhBytes != null) {
    roboto.addFont(Future<ByteData>.value(naskhBytes));
  }
  await roboto.load();

  final cairo = FontLoader('Cairo');
  for (final name in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$name.ttf');
    if (!file.existsSync()) continue;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  await cairo.load();

  if (naskhBytes != null) {
    final naskh = FontLoader('NotoSansArabic')
      ..addFont(Future<ByteData>.value(naskhBytes));
    await naskh.load();
  }

  // الخط الافتراضي للاختبار: عربي، عشان أي نص من غير عائلة يترسم.
  final fallback = FontLoader('FlutterTest');
  if (naskhBytes != null) {
    fallback.addFont(Future<ByteData>.value(naskhBytes));
  }
  await fallback.load();
}

Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        // حالات فاضية من fake بدل السيرفر: الشريط بيطلع بحالة خطأ من غيرها.
        statusRepository: FakeStatusRepository(),
      ),
    );

Future<void> _capture(WidgetTester tester, String name, int index) async {
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/real_${name}_${index.toString().padLeft(2, '0')}.png'),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    mockRecordChannel();
    await _loadFonts();
  });

  testWidgets('حركة: حوار على شاشة حقيقية', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat(lastMessageAt: _fixedTime)],
    );
    await tester.pumpWidget(_app(repo));
    // أول تشغيل بيفتح حوار إذن الإشعارات فوق القايمة الحقيقية.
    // اللوجو بيتحمّل هنا زي باقي اللقطات (الجولدن القديم كان مصوّر قبل ما
    // الصورة توصل). من غير settle: الاختبار ده بيقيس الحركة بين فريمات.
    await precacheShotImages(tester, settle: false);
    // الحركة بتتأكد بحقائق (الحوار بيكبر بين أول فريم وآخر فريم)،
    // واللقطة المرجعية للفريم المستقر بس — الفريمات الوسيطة بتختلف من
    // جهاز لجهاز (anti-aliasing + طور الحركة) فكانت بتفشل عشوائي.
    Rect? first;
    for (var i = 0; i < 7; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 1 : 33));
      final f = find.text('مش دلوقتي');
      if (f.evaluate().isEmpty) continue;
      final r = tester.getRect(f.first);
      first ??= r;
      if (i == 6) {
        expect(r, isNot(equals(first)), reason: 'الحوار مش بيتحرك');
      }
    }
    await tester.pumpAndSettle();
    await _capture(tester, 'dialog', 0);
  });

  testWidgets('حركة: قايمة المحادثات ← المحادثة', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat(lastMessageAt: _fixedTime)],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'إزيك يا عبدالله، أخبارك إيه؟'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me', content: 'تمام الحمد لله، إنت عامل إيه؟'),
          message(id: 'm3', chatId: 'chat-1', seq: 3, content: 'كله تمام. هتيجي بكرة؟'),
          message(id: 'm4', chatId: 'chat-1', seq: 4, senderId: 'me', content: 'أيوه، هكون هناك الساعة سبعة'),
          message(id: 'm5', chatId: 'chat-1', seq: 5, content: 'ماشي، مستنيك'),
        ],
      },
    );
    await tester.pumpWidget(_app(repo));
    // اللوجو في شريط القائمة: بيتحمّل قبل ما نبدأ نصوّر.
    await tester.pumpAndSettle();
    await precacheShotImages(tester);

    // أول تشغيل بيسأل عن إذن الإشعارات: بنقفله عشان الصف يبقى قابل للضغط.
    if (find.text('مش دلوقتي').evaluate().isNotEmpty) {
      await tester.tap(find.text('مش دلوقتي'));
      await tester.pumpAndSettle();
    }

    await _capture(tester, 'list', 0);

    // فتح المحادثة من الصف زي المستخدم.
    await tester.tap(find.text('سارة').first);
    // الأفاتار بيفتح في Hero. القياس بالبكسل (getRect) كان بيتفشل حتى على
    // نسخة 0.3.139.160 — التست كان بيلقط أول UserAvatar في الشجرة، وده صف
    // القايمة اللي تحت المسار مش اللي بيطير. بنتأكد من العقد الحقيقي:
    // Hero بنفس الـtag موجود في الشاشتين، واللقطة للمستقر بس.
    expect(
      find.byWidgetPredicate(
        (w) => w is Hero && w.tag == 'chat_avatar_chat-1',
      ),
      findsWidgets,
      reason: 'مفيش Hero للأفاتار أثناء الانتقال',
    );
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpAndSettle();
    await _capture(tester, 'chat', 0);
  });

  testWidgets('حركة: الشيت على شاشة حقيقية', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat(lastMessageAt: _fixedTime)],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'إزيك يا عبدالله، أخبارك إيه؟'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me', content: 'تمام الحمد لله، إنت عامل إيه؟'),
          message(id: 'm3', chatId: 'chat-1', seq: 3, content: 'كله تمام. هتيجي بكرة؟'),
          message(id: 'm4', chatId: 'chat-1', seq: 4, senderId: 'me', content: 'أيوه، هكون هناك الساعة سبعة'),
          message(id: 'm5', chatId: 'chat-1', seq: 5, content: 'ماشي، مستنيك'),
        ],
      },
    );
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await precacheShotImages(tester);

    if (find.text('مش دلوقتي').evaluate().isNotEmpty) {
      await tester.tap(find.text('مش دلوقتي'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byIcon(Icons.chat_rounded));
    // الشيت بيكبر: نفس القاعدة — حقائق للحركة، لقطة للمستقر.
    Rect? option0;
    for (var i = 0; i < 7; i++) {
      await tester.pump(Duration(milliseconds: i == 0 ? 1 : 33));
      final f = find.text('خيار 0');
      if (f.evaluate().isEmpty) continue;
      final r = tester.getRect(f.first);
      option0 ??= r;
      if (i == 6) {
        expect(r, isNot(equals(option0)), reason: 'الشيت مش بيتحرك');
      }
    }
    await tester.pumpAndSettle();
    await _capture(tester, 'sheet', 0);
  });
}
