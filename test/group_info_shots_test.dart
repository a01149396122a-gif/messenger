@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// لقطات شاشة معلومات المجموعة.
/// flutter test test/group_info_shots_test.dart --update-goldens

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync();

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
  final arabic = File('/tmp/fonts/NotoSansArabic.ttf');
  if (arabic.existsSync()) {
    final noto = FontLoader('Noto Sans Arabic');
    noto.addFont(
      Future<ByteData>.value(ByteData.view(arabic.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

ChatSummary _group() => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(userId: 'friend', role: ChatRole.owner, username: 'sara', displayName: 'سارة'),
        ChatMemberInfo(userId: 'me', role: ChatRole.admin, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'u3', role: ChatRole.member, username: 'omar', displayName: 'عمر'),
        ChatMemberInfo(userId: 'u4', role: ChatRole.reader, username: 'hala', displayName: 'هالة'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  Future<void> shoot(WidgetTester tester, String name, {required bool dark}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(chats: <ChatSummary>[_group()]);
    final base = dark ? AppTheme.dark() : AppTheme.light();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: GroupInfoScreen(
          repository: repo,
          chat: _group(),
          me: repo.me,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/group_info_$name.png'),
    );
  }

  testWidgets('معلومات المجموعة — نهاري', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'light', dark: false);
  });

  testWidgets('معلومات المجموعة — ليلي', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'dark', dark: true);
  });
}
