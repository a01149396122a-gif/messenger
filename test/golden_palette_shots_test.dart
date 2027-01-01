@Tags(['golden'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fake_repository.dart';
import 'record_channel_mock.dart';

const AppUser _me = AppUser(id: 'me', username: 'a', displayName: 'عبدالله', onboarded: true);
ChatSummary _chat() => const ChatSummary(id: 'chat-1', type: ChatType.direct, title: '', myRole: ChatRole.owner, seq: 10,
  members: <ChatMemberInfo>[
    ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'a', displayName: 'عبدالله'),
    ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 'b', displayName: 'عمرو'),
  ]);
FakeRepository _repo() {
  final at = DateTime(2026, 12, 24, 9, 20);
  ChatMessage m(String id, int seq, String t, {String s = 'friend', int min = 0, String? reply}) => ChatMessage(
      id: id, chatId: 'chat-1', seq: seq, senderId: s, content: t, createdAt: at.add(Duration(minutes: min)), replyTo: reply);
  return FakeRepository(me: _me, chats: <ChatSummary>[_chat()], messages: <String, List<ChatMessage>>{
    'chat-1': <ChatMessage>[
      // مزيج واضح: صادرين، واردين، ورد على صادر — عشان ألوان الفقاعات
      // تتقاس بالناحية مش بالعين.
      m('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
      m('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح', s: 'me', min: 1),
      m('m3', 3, 'جامد والله، ألف مبروك', reply: 'm2', min: 2),
      m('m4', 4, 'ربنا يكرمك', s: 'me', min: 3),
      m('m5', 5, 'هتيجي القعدة النهاردة؟', min: 4),
      m('m6', 6, 'الساعة ٧ في القهوة', min: 4),
    ],
  });
}
Future<void> _fonts() async {
  Future<void> load(String f, List<String> p) async {
    final l = FontLoader(f);
    for (final x in p) { final file = File(x); if (file.existsSync()) l.addFont(Future<ByteData>.value(ByteData.view(Uint8List.fromList(file.readAsBytesSync()).buffer))); }
    await l.load();
  }
  await load('Cairo', <String>['assets/fonts/cairo/Cairo-Regular.ttf','assets/fonts/cairo/Cairo-Medium.ttf','assets/fonts/cairo/Cairo-SemiBold.ttf','assets/fonts/cairo/Cairo-Bold.ttf']);
  await load('NotoSansArabic', <String>['assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf']);
  await load('Roboto', <String>['assets/fonts/cairo/Cairo-Regular.ttf']);
}
void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{'battery_exemption_prompt_v1': true}));
  /// لقطة الباليت الذهبي في شاشة المحادثة (412).
  testWidgets('golden palette', (tester) async {
    PaletteStore.current.value = AppPalette.golden;
    addTearDown(() => PaletteStore.current.value = AppPalette.waDark);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (c, ch) => Directionality(textDirection: TextDirection.rtl, child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'Cairo'), child: ch ?? const SizedBox.shrink())),
      home: ChatScreen(repository: _repo(), me: _me, chat: _chat())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/golden_412.png'));
  });
}
