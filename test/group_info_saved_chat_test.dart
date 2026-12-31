import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/media_gallery_screen.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

String get _sdkFonts {
  final e = Platform.environment['FLUTTER_ROOT'];
  final r = e != null && e.isNotEmpty
      ? e
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$r/bin/cache/artifacts/material_fonts';
}

Future<void> _loadFonts() async {
  final i = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (i.existsSync()) {
    final f = FontLoader('MaterialIcons');
    f.addFont(Future<ByteData>.value(ByteData.view(i.readAsBytesSync().buffer)));
    await f.load();
  }
  final c = FontLoader('Cairo');
  var has = false;
  for (final w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$w.ttf');
    if (!file.existsSync()) continue;
    has = true;
    c.addFont(
        Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)));
  }
  if (has) await c.load();
}

const ChatMemberInfo _meM = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.owner,
  username: 'abdullah',
  displayName: 'عبدالله',
);
const ChatMemberInfo _peer = ChatMemberInfo(
  userId: 'u3',
  role: ChatRole.member,
  username: 'qacrawler3',
  displayName: 'QA Peer',
);

ChatSummary _group() => const ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.owner,
      seq: 12,
      members: <ChatMemberInfo>[_meM, _peer],
      lastMessageText: 'تمام',
    ).copyWith(lastMessageAt: DateTime(2026, 12, 20, 22, 40));

/// «الرسائل المحفوظة» = جروب بعضو واحد: أنا.
ChatSummary _saved() => const ChatSummary(
      id: 'saved-1',
      type: ChatType.group,
      title: 'الرسائل المحفوظة',
      myRole: ChatRole.owner,
      seq: 3,
      members: <ChatMemberInfo>[_meM],
      lastMessageText: 'ملاحظة',
    ).copyWith(lastMessageAt: DateTime(2026, 12, 21, 9, 0));

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

Future<void> _pump(WidgetTester tester, ChatSummary chat) async {
  final repo = FakeRepository(chats: <ChatSummary>[chat]);
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(GroupInfoScreen(
    repository: repo,
    chat: chat,
    me: repo.me,
  )));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('١) إضافة في جروب عادي بيفتح «ضيف عضو»', (tester) async {
    await _pump(tester, _group());
    expect(find.text('إضافة'), findsOneWidget);
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();
    expect(find.text('ضيف عضو'), findsWidgets);
  });

  testWidgets('٢) المحفوظات: مفيش «إضافة» ولا «ضيف عضو»', (tester) async {
    await _pump(tester, _saved());
    expect(find.text('إضافة'), findsNothing);
    expect(find.text('ضيف عضو'), findsNothing);
  });

  testWidgets('٣) بحث بيفتح شيت البحث', (tester) async {
    await _pump(tester, _group());
    await tester.tap(find.text('بحث'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SearchMessagesSheet), findsOneWidget);
  });

  testWidgets('٤) الوسائط بيفتح المعرض', (tester) async {
    await _pump(tester, _group());
    await tester.tap(find.byIcon(Icons.photo_library_outlined).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ChatMediaGalleryScreen), findsOneWidget);
  });

  testWidgets('٥) قائمة العضو فيها إزالة', (tester) async {
    await _pump(tester, _group());
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    expect(find.text('شيله من المجموعة'), findsOneWidget);
  });
}
