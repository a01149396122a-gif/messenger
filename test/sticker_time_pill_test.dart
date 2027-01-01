import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// وقت الملصق: كبسولة شفافة على ركن الملصق، مش نص عريان على خلفية المحادثة.
///
/// العيب (بناء ٣٢٤): الوقت والتكات كانوا بيتترسموا تحت الملصق من غير أي
/// خلفية. على خلفية المحادثة اللي فيها نقوش، الوقت الباهت كان بيضيع.
/// واتساب أندرويد بيحطهم في كبسولة سوداء شفافة على ركن الملصق نفسه.
///
/// flutter test test/sticker_time_pill_test.dart
const String _stickerAsset = 'assets/stickers/fluent/love_01.webp';

/// نفس لون وحواف الكبسولة في `chat_screen.dart` (`_StickerMetaPill`).
///
/// اللون اتغيّر من أسود ٤٥٪ (`0x73000000`) لأسود ٦٥٪ (`0xA6000000`) لأجل
/// التباين (`chat_screen.dart` — تعليق `_StickerMetaPill.background`)،
/// والتست كان لسه على اللون القديم.
const Color _pillBackground = Color(0xA6000000);
const Color _pillText = Color(0xFFFFFFFF);

ChatSummary _direct() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 2,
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

final Finder _stickerFinder = find.byWidgetPredicate(
  (Widget widget) =>
      widget is Image && stickerAssetOf(widget.image)?.assetName == _stickerAsset,
);

final Finder _pillFinder = find.byWidgetPredicate(
  (Widget widget) =>
      widget is DecoratedBox &&
      widget.decoration is BoxDecoration &&
      (widget.decoration as BoxDecoration).color == _pillBackground,
);

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[_sticker()],
      },
    );
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(brightness: Brightness.dark, palette: AppPalette.waDark),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: _direct()),
    ));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.pumpAndSettle();
    expect(_stickerFinder, findsOneWidget, reason: 'الملصق مش ظاهر');
  }

  testWidgets('وقت الملصق جوه كبسولة على الملصق نفسه', (WidgetTester tester) async {
    await open(tester);

    expect(_pillFinder, findsOneWidget,
        reason: 'مفيش كبسولة حوالين وقت الملصق — الوقت لسه نص عريان');

    final Finder timeText = find.descendant(
        of: _pillFinder, matching: find.byType(Text));
    expect(timeText, findsOneWidget, reason: 'الوقت مش جوه الكبسولة');

    // النص فاتح على الغامق مهما كان الثيم.
    final Text widget = tester.widget<Text>(timeText);
    expect(widget.style?.color, _pillText,
        reason: 'لون الوقت مش فاتح على الكبسولة الغامقة');

    // التباين على أسوأ حالة (ملصق أبيض تحت الكبسولة) لازم يعدّي ٤٫٥:١
    // (AA للنص العادي). التست بيثبّت الحد ده، مش رقم اللون.
    final double ratio = _contrastOnWhite(_pillBackground);
    expect(ratio, greaterThanOrEqualTo(4.5),
        reason: 'تباين الوقت على ملصق أبيض ${ratio.toStringAsFixed(1)}:١ '
            '— أقل من ٤٫٥:١');

    // الكبسولة على الملصق مش تحته: مستطيلها بيتقاطع مع مستطيل الملصق.
    final Rect sticker = tester.getRect(_stickerFinder);
    final Rect pill = tester.getRect(_pillFinder);
    expect(pill.overlaps(sticker), isTrue,
        reason: 'الكبسولة برّه الملصق — رجعت لتحت تاني');
    expect(pill.bottom, lessThanOrEqualTo(sticker.bottom + 1),
        reason: 'الكبسولة نازلة تحت حرف الملصق');

    // الذيل النازل في الخط العربي («م») مايتقصّش: النص لازم يبقى جوه
    // الكبسولة بفراغ فوقه وتحته، مش ملزوق في حرفها.
    final Rect textRect = tester.getRect(timeText);
    expect(textRect.top - pill.top, greaterThanOrEqualTo(2),
        reason: 'النص ملزوق في أعلى الكبسولة');
    expect(pill.bottom - textRect.bottom, greaterThanOrEqualTo(2),
        reason: 'النص ملزوق في قاع الكبسولة — الذيل النازل بيتقص');
    expect(textRect.left - pill.left, greaterThanOrEqualTo(4),
        reason: 'الحشو الأفقي ضيق على الوقت والتك');
    expect(pill.right - textRect.right, greaterThanOrEqualTo(4),
        reason: 'الحشو الأفقي ضيق على الوقت والتك');
  });
}

/// الأصل جوه مزوّد الصورة: الملصق بيتفك بحجم الرسم، فالمزوّد بقى
/// `ResizeImage` حوالين `AssetImage` بدل `AssetImage` مباشرة. بنفك الغلاف
/// عشان التست يفضل بيقيس «الملصق ده معروض» مش شكل الـwidget.
AssetImage? stickerAssetOf(ImageProvider provider) {
  if (provider is ResizeImage) return stickerAssetOf(provider.imageProvider);
  return provider is AssetImage ? provider : null;
}

/// تباين اللون الناتج عن دمج [overlay] (شفاف) على ملصق أبيض مع النص الأبيض.
///
/// الكبسولة شفافة، فالسطح اللي المستخدم بيشوفه = دمج الأسود على الملصق
/// اللي تحتها. أسوأ حالة = ملصق أبيض.
double _contrastOnWhite(Color overlay) {
  final double srgb = 1 - overlay.a; // أسود فوق أبيض
  final double lin = srgb <= 0.03928
      ? srgb / 12.92
      : math.pow((srgb + 0.055) / 1.055, 2.4).toDouble();
  final double l = 0.2126 * lin + 0.7152 * lin + 0.0722 * lin;
  return (1.0 + 0.05) / (l + 0.05);
}
