import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/theme/chat_colors.dart';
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
      m('m1', 1, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح'),
      m('m2', 2, 'تمام', reply: 'm1', min: 1),
      m('m3', 3, 'هتيجي القعدة النهاردة؟', min: 2),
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
  await load('NotoNaskhArabic', <String>['assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf']);
  await load('Roboto', <String>['assets/fonts/cairo/Cairo-Regular.ttf']);
}

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{'battery_exemption_prompt_v1': true}));

  testWidgets('dump', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(),
      builder: (c, ch) => Directionality(textDirection: TextDirection.rtl, child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'Cairo'), child: ch ?? const SizedBox.shrink())),
      home: ChatScreen(repository: _repo(), me: _me, chat: _chat())));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // header + composer heights
    for (final t in tester.elementList(find.byType(Scaffold))) {
      final sc = tester.renderObject<RenderBox>(find.byType(Scaffold).first);
      debugPrint('METRIC scaffold=${sc.size}');
      break;
    }
    // bubbles
    for (final w in tester.widgetList<Container>(find.byType(Container))) {
      final d = w.decoration;
      if (d is BoxDecoration) {
        final r = tester.getRect(find.byWidget(w));
        if (r.width > 20 && r.height > 12 && r.height < 200) {
          debugPrint('METRIC container ${r.size} pad=${w.padding} constraints=${w.constraints} deco(color=${d.color},radius=${d.borderRadius},border=${d.border},shadow=${d.boxShadow?.length})');
        }
      }
    }
    // text runs
    for (final rp in tester.renderObjectList<RenderParagraph>(find.byType(RichText))) {
      final plain = rp.text.toPlainText();
      if (plain.trim().isEmpty) continue;
      final st = rp.text.style;
      final box = rp as RenderBox;
      final off = box.localToGlobal(Offset.zero);
      debugPrint('METRIC text "${plain.length > 24 ? plain.substring(0, 24) : plain}" size=${st?.fontSize} h=${st?.height} box=${box.size.width.toStringAsFixed(1)}x${box.size.height.toStringAsFixed(1)} at=${off.dx.toStringAsFixed(1)},${off.dy.toStringAsFixed(1)}');
    }
    debugPrint('METRIC tokens: radius=${Radii.bubble} tail=${Sizes.bubbleTailWidth}x${Sizes.bubbleTailHeight} gapSame=${Sizes.messageGapSameSender} gapDiff=${Sizes.messageGapDifferentSender} maxW=${Sizes.messageMaxWidthFraction} body=${ChatTypography.messageSize}/${ChatTypography.messageHeight} meta=${ChatTypography.timeSize} date=${ChatTypography.dateSize}');
  });
}
