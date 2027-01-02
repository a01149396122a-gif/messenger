@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_name_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// لقطات `⋮` في معلومات المجموعة وشاشة تعديل الاسم، 412 داكن.
/// SHOT_TAG=before|after flutter test test/group_info_menu_shots_test.dart --update-goldens

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf')
        .existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  await roboto.load();
  final arabic =
      File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  if (arabic.existsSync()) {
    final noto = FontLoader('Noto Sans Arabic');
    noto.addFont(
      Future<ByteData>.value(ByteData.view(arabic.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

ChatMemberInfo _m(String id, ChatRole role, String name) => ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

ChatSummary _group() => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: <ChatMemberInfo>[
        _m('owner', ChatRole.owner, 'سارة'),
        _m('me', ChatRole.admin, 'عبدالله'),
        _m('u3', ChatRole.member, 'عمر'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  final tag = Platform.environment['SHOT_TAG'] ?? 'after';

  ThemeData theme() {
    final base = AppTheme.dark();
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
    );
  }

  testWidgets('⋮ مفتوح — 412', skip: !_fontsReady, (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final chat = _group();
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: GroupInfoScreen(repository: repo, chat: chat, me: repo.me),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    final more = find.byKey(const Key('group-info-more'));
    if (more.evaluate().isNotEmpty) {
      await tester.tap(more);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/qa/group_info_menu_${tag}_412.png'),
    );
  });

  testWidgets('شاشة تعديل الاسم — 412', skip: !_fontsReady, (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(chats: <ChatSummary>[_group()]);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: GroupNameScreen(
          repository: repo,
          chatId: 'group-1',
          currentName: 'شلة الشغل',
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/qa/group_name_screen_${tag}_412.png'),
    );
  });
}
