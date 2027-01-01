@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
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
    final twemoji = File('/usr/lib/firefox-esr/fonts/TwemojiMozilla.ttf');
    if (twemoji.existsSync()) {
      d.addFont(Future<ByteData>.value(
          ByteData.view(twemoji.readAsBytesSync().buffer)));
    }
    await d.load();
  }
}

FakeRepository _repo() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(String id, int seq, String text,
          {String sender = 'friend', int minutes = 0}) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
        msg('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            sender: 'me', minutes: 2),
        msg('m3', 3, 'جامد والله، ألف مبروك', minutes: 4),
        msg('m4', 4, 'ربنا يكرمك. هتيجي القعدة بكره؟', sender: 'me', minutes: 6),
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة ٧', minutes: 7),
      ],
    },
  );
  repo.reactions['m3'] = const ReactionSummary(
    counts: <String, int>{'\u2764\ufe0f': 2, '\u{1F602}': 1},
    mine: '\u2764\ufe0f',
    reactors: <String, List<String>>{
      '\u2764\ufe0f': <String>['friend', 'sara'],
      '\u{1F602}': <String>['friend'],
    },
  );
  repo.lastSeen['friend'] = DateTime(2026, 12, 20, 21, 42);
  repo.readCeiling = 5;
  return repo;
}

Widget _app() {
  final base = AppTheme.light();
  final theme = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: AppFonts.chatFamily),
    extensions: <ThemeExtension<dynamic>>[AppChatColors.light],
  );
  final repo = _repo();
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

Future<void> _boot(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)));
  await tester.pumpAndSettle();
}

Finder get _bubble => find.text('أكيد، نتقابل بكره الساعة ٧');

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('idle', (tester) async {
    await _boot(tester);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/press/idle.png'));
  });

  testWidgets('held', (tester) async {
    await _boot(tester);
    final g = await tester.startGesture(tester.getCenter(_bubble));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/press/held.png'));
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('moved25', (tester) async {
    await _boot(tester);
    final c = tester.getCenter(_bubble);
    final g = await tester.startGesture(c);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await g.moveTo(c + const Offset(0, -25));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('shots/press/moved25.png'));
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('chips_idle', (tester) async {
    await _boot(tester);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/press/chips_idle.png'));
  });

  testWidgets('chips_held', (tester) async {
    await _boot(tester);
    // الشريحة بقت بتكتب العدد بأرقام عربية، فبندوّر على الإيموجي بس.
    final chip = find.textContaining('\u2764\ufe0f');
    final g = await tester.startGesture(tester.getCenter(chip.first));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/press/chips_held.png'));
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('quick_held', (tester) async {
    await _boot(tester);
    await tester.longPress(_bubble);
    await tester.pumpAndSettle();
    final emoji = find.text('\u2764\ufe0f').last;
    final g = await tester.startGesture(tester.getCenter(emoji));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/press/quick_held.png'));
    await g.up();
    await tester.pumpAndSettle();
  });
}
