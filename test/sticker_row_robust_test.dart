// الملصق لازم يبان ويتلمس مهما كان شكل الصف الجاي من السيرفر.
//
// العيوب اللي الاختبار ده بيحرسها (من جهاز المستخدم، بناء ٣١٦):
//  • أول فتح لجروب: رسالة الملصق بتظهر «طابع وقت بس» — مفيش صورة ولا
//    فقاعة. السبب إن الصف بييجي بعمود نوع مش `sticker` (صف قديم/حمولة
//    مختصرة)، فكان بيعدّي على مسار الفقاعة العادية بمحتوى فاضي.
//  • الضغط المطول على الملصق مابيفتحش قائمة أفعال (مفيش حاجة تتلمس).
//
// بيتشغل بـ: flutter test test/sticker_row_robust_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'message_menu_test_utils.dart';

class _Granted implements PermissionGateway {
  const _Granted();
  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openNotificationSettings() async {}
  @override
  Future<bool> openAutostartSettings() async => false;
  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;
  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => true;
  @override
  Future<bool> requestIgnoreBatteryOptimizations() async => true;
}

ChatSummary groupChat() => ChatSummary(
      id: 'chat-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.member,
      seq: 1,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
        ChatMemberInfo(
            userId: 'third',
            role: ChatRole.member,
            username: 'omar',
            displayName: 'عمر'),
      ],
    );

ChatMessage row({
  String id = 'm1',
  required String type,
  String content = '',
  Map<String, dynamic>? metadata,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: content,
      type: type,
      createdAt: DateTime(2026, 12, 27, 12),
      metadata: metadata,
    );

Future<void> pumpChat(WidgetTester tester, ChatMessage message) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ChatSummary chat = groupChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[message],
    },
  );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext c, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatScreen(
      repository: repo,
      me: repo.me,
      chat: chat,
      permissionService: PermissionService(gateway: const _Granted()),
    ),
  ));
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Map<String, dynamic> stickerMeta = <String, dynamic>{
    'path': 'assets/stickers/fluent/approve_01.webp',
    'pack_id': 'fluent',
    'width': 132,
    'height': 132,
  };

  testWidgets('صف نوعه text بميتاداتا ملصق: بيتعرض ملصق مش فقاعة فاضية',
      (tester) async {
    // من غير `pack_id`: الحقل الوحيد اللي بيفضل هو مسار أصل الملصقات —
    // ده بالظبط اللي كان بيخلّي الصف يعدّي على مسار الفقاعة الفاضية.
    await pumpChat(
        tester,
        row(type: 'text', metadata: <String, dynamic>{
          'path': 'assets/stickers/fluent/approve_01.webp',
          'width': 132,
          'height': 132,
        }));
    // بنقيس الصورة نفسها (أصل الملصق) مش أي Image في الشاشة: الأفاتار
    // صورة برضه، وكان بيخلّي التست يعدّي والملصق مش معروض.
    final Finder stickerImage = find.byWidgetPredicate((Widget w) =>
        w is Image &&
        (stickerAssetOf(w.image)?.assetName.contains('approve_01') ?? false));
    expect(stickerImage, findsOneWidget,
        reason: 'الملصق مااتعرضش — الصف عدّى على مسار الفقاعة الفاضية');
  });

  testWidgets('ملصق عادي: الضغط المطول بيفتح قائمة الأفعال', (tester) async {
    await pumpChat(tester, row(type: 'sticker', metadata: stickerMeta));
    await tester.longPress(find.byType(Image).first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(messageMenuLabel('رد على الرسالة'), findsWidgets,
        reason: 'الضغط المطول على الملصق مافتحش قائمة الرسالة');
    expect(messageMenuLabel('حذف عندي'), findsWidgets);
  });

  testWidgets('أصل الملصق مش موجود: بديل ظاهر بدل مربع فاضي', (tester) async {
    await pumpChat(
      tester,
      row(type: 'sticker', metadata: <String, dynamic>{
        'path': 'assets/stickers/fluent/missing_sticker.webp',
        'pack_id': 'fluent',
      }),
    );
    expect(find.text('ملصق مش متاح'), findsOneWidget,
        reason: 'الأصل الناقص بيسيب مربع فاضي بدل ما يقول للمستخدم');
  });
}

/// الأصل جوه مزوّد الصورة: الملصق بيتفك بحجم الرسم، فالمزوّد بقى
/// `ResizeImage` حوالين `AssetImage` بدل `AssetImage` مباشرة. بنفك الغلاف
/// عشان التست يفضل بيقيس «الملصق ده معروض» مش شكل الـwidget.
AssetImage? stickerAssetOf(ImageProvider provider) {
  if (provider is ResizeImage) return stickerAssetOf(provider.imageProvider);
  return provider is AssetImage ? provider : null;
}
