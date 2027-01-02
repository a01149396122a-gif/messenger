@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// لقطات معلومات المجموعة بالتابات على عرض 412 داكن.
///
/// SHOT_TAG=before flutter test test/group_info_tabs_shots_test.dart --update-goldens
/// SHOT_TAG=after  flutter test test/group_info_tabs_shots_test.dart --update-goldens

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
  // العربي بعيلة مستقلة: عيلة Roboto في بيئة الاختبار بترجع مربعات للنص
  // العربي، و«Noto Sans Arabic» بتشتغل زي ما هي.
  final arabic = File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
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
        _m('u4', ChatRole.member, 'هالة'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  final tag = Platform.environment['SHOT_TAG'] ?? 'after';

  Future<void> shoot(WidgetTester tester, String name, {String? tab}) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final chat = _group();
    // ٦ صور في المحادثة عشان تاب الوسائط يعرض شبكة مصغرات فعلية.
    final images = <ChatMessage>[
      for (var i = 0; i < 6; i++)
        ChatMessage(
          id: 'img-$i',
          chatId: 'group-1',
          seq: 10 + i,
          senderId: 'owner',
          content: 'صورة',
          type: 'image',
          createdAt: DateTime(2026, 12, 20, 20, i),
          metadata: <String, dynamic>{'path': 'https://example.invalid/$i.jpg'},
        ),
    ];
    final repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{'group-1': images},
    );
    repo.descriptions['group-1'] = 'اجتماع كل يوم حد الساعة ٦';
    final base = AppTheme.dark();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: GroupInfoScreen(
          repository: repo,
          chat: chat,
          me: repo.me,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    if (tab != null) {
      final finder = find.descendant(
        of: find.byType(TabBar),
        matching: find.text(tab),
      );
      if (finder.evaluate().isNotEmpty) {
        await tester.tap(finder.first);
        // أثر الدوسة (ripple) لازم يخف قبل اللقطة.
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/qa/group_info_tabs_${name}_${tag}_412.png'),
    );
  }

  testWidgets('معلومات المجموعة — تاب الأعضاء 412', skip: !_fontsReady,
      (tester) async {
    await shoot(tester, 'members');
  });

  testWidgets('معلومات المجموعة — تاب الوسائط 412', skip: !_fontsReady,
      (tester) async {
    await shoot(tester, 'media', tab: 'الوسائط');
  });

  testWidgets('معلومات المجموعة — تاب الإعدادات 412', skip: !_fontsReady,
      (tester) async {
    await shoot(tester, 'settings', tab: 'الإعدادات');
  });
}
