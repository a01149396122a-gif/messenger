@Tags(['golden'])
library;

// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../avatar_fixtures.dart' show resetAvatars;
import '../fake_repository.dart';
import '../record_channel_mock.dart';

/// لقطات (goldens) لتاب «الأعضاء» في معلومات المجموعة — دليل بصري على أن
/// أفاتار صف العضو بقى 48dp زي مرجع أندرويد
/// (`docs/wa-reference/group-info/README.md` سطر ٢١، قسم ٢، فريم `f118`).
///
/// الملف ده لقطات بس: مفيش أي تأكيد سلوكي هنا (ده في
/// `test/group_info_member_avatar_test.dart`). بيتشغل بـ:
///   flutter test test/shots/qa_group_info_member_avatar_shots_test.dart \
///     --update-goldens
///
/// الصور المرجعية: `test/shots/qa/group_info_members_avatar_*_dark.png`.
/// الخطوط كلها من الريبو أو من SDK فلاتر — مفيش أي شبكة.

/// مجلد خطوط SDK (MaterialIcons) — من FLUTTER_ROOT أو من مسار التنفيذ.
String get _sdkFonts {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  final String root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

const List<String> _appFontWeights = <String>[
  'Regular',
  'Medium',
  'SemiBold',
  'Bold',
];

/// بيحمّل أيقونات ماتيريال وخط Cairo من ملفات موجودة في الريبو/SDK.
///
/// من غير ده النص بيطلع مربعات واللقطة ما تبقاش دليل على حاجة.
Future<void> _loadFonts() async {
  final File iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (!iconFile.existsSync()) {
    fail('مفيش خط أيقونات ماتيريال في $_sdkFonts — اللقطة مش هتبقى دليل.');
  }
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(
    Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
  );
  await icons.load();

  final FontLoader cairo = FontLoader(AppFonts.family);
  var loaded = false;
  for (final String weight in _appFontWeights) {
    final File file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    loaded = true;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (!loaded) {
    fail('مفيش خط Cairo في assets/fonts/cairo — اللقطة مش هتبقى دليل.');
  }
  await cairo.load();

  // الخط الافتراضي في الاختبار (FlutterTest) بيرسم مربعات؛ بنملّيه بنفس
  // خط الواجهة عشان أي نص من غير عائلة صريحة يبان عربي عادي.
  final FontLoader testFont = FontLoader('FlutterTest');
  testFont.addFont(
    Future<ByteData>.value(ByteData.view(
      File('assets/fonts/cairo/Cairo-Regular.ttf').readAsBytesSync().buffer,
    )),
  );
  await testFont.load();
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

/// أعضاء صناعيون بلا صور: الأفاتار بيرجع للدايرة الرمادية + أيقونة الشخص،
/// وده اللي بيخلّي مقاس الدايرة (40 قبل / 48 بعد) مقروء في اللقطة.
ChatMemberInfo _member(String id, ChatRole role, String name) => ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

ChatSummary _group() => ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.owner,
      seq: 22,
      members: <ChatMemberInfo>[
        _member('me', ChatRole.owner, 'عبدالله'),
        _member('sara', ChatRole.admin, 'سارة'),
        _member('omar', ChatRole.member, 'عمر'),
        _member('mona', ChatRole.member, 'منى'),
        _member('mohamed', ChatRole.member, 'محمد عبد الرحمن السيد'),
      ],
      lastMessageText: 'تمام، نتقابل بكره',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: AppFonts.family),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadFonts);
  setUp(mockRecordChannel);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
  });
  tearDown(resetAvatars);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required Size size,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ChatSummary chat = _group();
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: FakeRepository(me: _me, chats: <ChatSummary>[chat]),
      chat: chat,
      me: _me,
    )));
    await tester.pumpAndSettle();

    // تاب الأعضاء هو الافتراضي؛ بنتأكد إن الصفوف مرسومة قبل اللقطة.
    expect(find.byType(GroupMemberRow), findsWidgets);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('qa/$name.png'),
    );
  }

  testWidgets('معلومات المجموعة — تاب الأعضاء 360 داكن', (tester) async {
    await shoot(tester, 'group_info_members_avatar_360_dark',
        size: const Size(360, 800));
  });

  testWidgets('معلومات المجموعة — تاب الأعضاء 412 داكن', (tester) async {
    await shoot(tester, 'group_info_members_avatar_412_dark',
        size: const Size(412, 915));
  });
}
