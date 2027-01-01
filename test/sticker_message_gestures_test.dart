import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';
import 'record_channel_mock.dart';

/// الملصق في المحادثة: مالوش فقاعة (زي واتساب)، بس لازم يبقى له **غلاف
/// لمس** زي أي رسالة تانية — وإلا يبقى مستحيل ترد عليه أو تسحبه أو تحذفه.
///
/// قبل الإصلاح كان [_bubbleCore] بيرجّع صف الملصق بدري، فبيتخطى
/// الـGestureDetector وSwipeToReply: مفيش منيو، مفيش سحب للرد، والتحديد
/// المتعدد مش واصل.
///
/// flutter test test/sticker_message_gestures_test.dart
const String _stickerAsset = 'assets/stickers/fluent/love_01.webp';

ChatSummary _direct() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 3,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
      ],
    );

ChatMessage _text() => ChatMessage(
      id: 'm1',
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: 'الأولى',
      createdAt: DateTime(2026, 12, 24, 11, 0),
    );

ChatMessage _sticker() => ChatMessage(
      id: 'm2',
      chatId: 'chat-1',
      seq: 2,
      senderId: 'friend',
      content: '',
      type: 'sticker',
      createdAt: DateTime(2026, 12, 24, 11, 1),
      metadata: <String, dynamic>{
        'path': _stickerAsset,
        'pack_id': 'builtin-fluent',
      },
    );

FakeRepository _repo({List<ChatMessage>? messages}) => FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': messages ?? <ChatMessage>[_text(), _sticker()],
      },
    );

Widget _wrap(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(
          brightness: Brightness.dark, palette: AppPalette.waDark),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

/// الملصق نفسه على الشاشة (مش أي صورة تانية زي صور البروفايل).
///
/// مش `find.image` عن قصد: دي بتعتمد على إصدار Flutter، والفحص بالـwidget
/// نفسه بيشتغل على أي إصدار.
/// الأصل جوه مزوّد الصورة: الملصق بيتفك بحجم الرسم، فالمزوّد بقى
/// `ResizeImage` حوالين `AssetImage` بدل `AssetImage` مباشرة (perf-p21).
/// بنفك الغلاف عشان التست يفضل بيقيس «الملصق ده معروض» مش شكل الـwidget.
AssetImage? _stickerAssetOf(ImageProvider provider) {
  if (provider is ResizeImage) return _stickerAssetOf(provider.imageProvider);
  return provider is AssetImage ? provider : null;
}

final Finder _stickerFinder = find.byWidgetPredicate(
  (Widget widget) =>
      widget is Image && _stickerAssetOf(widget.image)?.assetName == _stickerAsset,
);

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {List<ChatMessage>? messages}) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _repo(messages: messages);
    await tester.pumpWidget(
      _wrap(ChatScreen(repository: repo, me: repo.me, chat: _direct())),
    );
    await settle(tester);
    expect(_stickerFinder, findsOneWidget,
        reason: 'الملصق مش ظاهر في المحادثة');
  }

  testWidgets('الضغط المطول على الملصق بيفتح منيو الرسالة', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.longPress(_stickerFinder);
    await settle(tester);
    expect(
      find.byType(MessageActionsOverlay),
      findsOneWidget,
      reason: 'منيو الرسالة مافتحش بالضغط المطول على الملصق',
    );
  });

  testWidgets('السحب على الملصق بيسلّح الرد', (WidgetTester tester) async {
    await open(tester);
    final Offset center = tester.getCenter(_stickerFinder);
    final TestGesture gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 90; i++) {
      await gesture.moveBy(const Offset(1, 0));
      await tester.pump(const Duration(milliseconds: 4));
    }
    await gesture.up();
    await settle(tester);
    expect(
      find.byTooltip('إلغاء الرد'),
      findsOneWidget,
      reason: 'بانر الرد ماظهرش بعد سحب الملصق',
    );
  });

  testWidgets('وضع التحديد المتعدد: الدوس على الملصق بيحدده', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.longPress(find.text('الأولى'));
    await settle(tester);
    await tapMessageMenuLabel(tester, 'تحديد رسايل');
    await settle(tester);
    expect(find.textContaining('محدد'), findsOneWidget,
        reason: 'وضع التحديد مافتحش');

    await tester.tap(_stickerFinder);
    await settle(tester);
    expect(
      find.textContaining('٢ محدد'),
      findsOneWidget,
      reason: 'الدوس على الملصق ماضافوش للتحديد',
    );
  });

  testWidgets('الضغطة القصيرة على الملصق مابتعملش أي حاجة', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.tap(_stickerFinder);
    await settle(tester);
    expect(find.byType(MessageActionsOverlay), findsNothing,
        reason: 'الضغطة القصيرة فتحت منيو الرسالة');
    expect(find.textContaining('محدد'), findsNothing,
        reason: 'الضغطة القصيرة فتحت وضع التحديد');
    expect(find.byType(ChatScreen), findsOneWidget,
        reason: 'الضغطة القصيرة عملت تنقّل');
  });

  testWidgets('شكل الملصق زي ما هو: نفس المقاس من غير فقاعة', (
    WidgetTester tester,
  ) async {
    await open(tester);
    // المقاس الافتراضي مصدره الثابت المشترك؛ الغلاف مابيغيّرش المقاس.
    expect(tester.getSize(_stickerFinder),
        const Size(Sizes.stickerDisplaySide, Sizes.stickerDisplaySide));
  });
}
