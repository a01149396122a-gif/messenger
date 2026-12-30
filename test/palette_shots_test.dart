@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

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
    final l = FontLoader('MaterialIcons');
    l.addFont(Future<ByteData>.value(
        ByteData.view(iconFile.readAsBytesSync().buffer)));
    await l.load();
  }
  final roboto = FontLoader('Roboto');
  for (final n in <String>['Regular', 'Medium', 'Bold']) {
    final f = File('$_sdkFonts/Roboto-$n.ttf');
    if (!f.existsSync()) continue;
    roboto.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await roboto.load();
  final cairo = FontLoader(AppFonts.family);
  for (final n in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/cairo/Cairo-$n.ttf');
    if (!f.existsSync()) continue;
    cairo.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await cairo.load();
  final naskhFile = File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  if (naskhFile.existsSync()) {
    final n = FontLoader(AppFonts.chatFamily);
    n.addFont(Future<ByteData>.value(
        ByteData.view(naskhFile.readAsBytesSync().buffer)));
    await n.load();
    final d = FontLoader('FlutterTest');
    d.addFont(Future<ByteData>.value(
        ByteData.view(naskhFile.readAsBytesSync().buffer)));
    await d.load();
  }
}

FakeRepository _repo() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(
    String id,
    int seq,
    String text, {
    String sender = 'friend',
    int minutes = 0,
    String type = 'text',
    Map<String, dynamic>? meta,
  }) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        type: type,
        metadata: meta,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'شوف الصورة دي من المشتل', sender: 'me', minutes: 0),
        msg('m2', 2, '', type: 'image', sender: 'me',
            meta: <String, dynamic>{'path': 'chat-1/pink.png'}, minutes: 1),
        msg('m3', 3, '', type: 'voice', meta: <String, dynamic>{'path': 'chat-1/v1.m4a', 'duration': 12}, minutes: 2),
        msg('m4', 4, '', type: 'voice', sender: 'me', meta: <String, dynamic>{'path': 'chat-1/v2.m4a', 'duration': 47}, minutes: 3),
        msg('m5', 5, '', type: 'file', meta: <String, dynamic>{'path': 'chat-1/f1.pdf', 'name': 'تقرير-المراجعة.pdf', 'size': 2411520, 'mime': 'application/pdf'}, minutes: 4),
        msg('m6', 6, 'تمام، نتقابل بكره', sender: 'me', minutes: 5),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime(2026, 12, 20, 21, 42);
  repo.readCeiling = 6;
  return repo;
}

Widget _app(FakeRepository repo, AppPalette palette) {
  final base = AppTheme.dark();
  final theme = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: AppFonts.chatFamily),
    extensions: <ThemeExtension<dynamic>>[
      palette.toChatColors(),
      palette,
    ],
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    theme: theme,
    home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
  );
}

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaCache.debugResolver = (String path, String? bucket) async {
      final f = path.endsWith('.m4a')
          ? File('test/fixtures/v.m4a')
          : File('test/fixtures/pink.png');
      return f.existsSync() ? f : null;
    };
  });
  tearDown(() => MediaCache.debugResolver = null);

  for (final AppPalette preset in AppPalette.presets) {
    testWidgets(preset.name, (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = _repo();
      await tester.runAsync(() async {
        await tester.pumpWidget(_app(repo, preset));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 700));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 700));
        await tester.pump();
      });
      await tester.runAsync(() async {
        await precacheImage(
          FileImage(File('test/fixtures/pink.png')),
          tester.element(find.byType(MaterialApp)),
        );
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('shots/palette/${preset.name}.png'));
    });
  }
}
