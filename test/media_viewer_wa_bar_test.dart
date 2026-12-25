import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';

/// مطابقة عارض الميديا مع الفيديو المرجعي: شريط علوي (رجوع يمين + عنوان
/// سطرين + ٤ أيقونات شمال)، قائمة ⋮ بالأفعال اللي ليها مسار حقيقي بس،
/// وشريط تفاعل (👍 ❤️ + منتقي إيموجي) مع زر «رد».
ChatMessage message({String id = 'm1'}) => ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: 1,
      senderId: 'friend',
      content: '',
      type: 'image',
      createdAt: DateTime(2026, 12, 20),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File file;

  // 1×1 PNG صحيحة.
  final List<int> png = <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
    0x54, 0x78, 0xDA, 0x63, 0xFC, 0xCF, 0xC0, 0x50,
    0x0F, 0x00, 0x04, 0x85, 0x01, 0x80, 0x84, 0xA9,
    0x8C, 0x21, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
    0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer_bar');
    file = File('${dir.path}/photo.png')..writeAsBytesSync(png);
  });

  Future<void> pump(
    WidgetTester tester, {
    Future<bool> Function(ChatMessage)? onStar,
    Future<bool> Function(ChatMessage)? onEdit,
    Future<bool> Function(ChatMessage)? onViewInChat,
    Future<bool> Function(ChatMessage)? onDelete,
    Future<bool> Function(ChatMessage, String)? onReact,
    void Function(ChatMessage)? onReply,
    bool Function(ChatMessage)? isStarred,
    Future<bool> Function(File, String)? onSave,
    String chatTitle = 'وصف المعان',
    int count = 2,
    Size size = const Size(412, 915),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: MediaViewer(
        items: <MediaViewerItem>[
          for (var i = 0; i < count; i++)
            MediaViewerItem(
              path: 'uid-1/photo$i.png',
              senderName: 'أنت',
              message: message(id: 'm$i'),
            ),
        ],
        chatTitle: chatTitle,
        resolveFile: (String path) async => file,
        onSave: onSave,
        onStar: onStar,
        onEdit: onEdit,
        onViewInChat: onViewInChat,
        onDelete: onDelete,
        onReact: onReact,
        onReply: onReply,
        isStarred: isStarred,
      ),
    ));
    await tester.pump();
  }

  testWidgets('الشريط العلوي: رجوع في اليمين و٤ أيقونات على الشمال بالترتيب',
      (tester) async {
    await pump(
      tester,
      onStar: (_) async => true,
      onEdit: (_) async => true,
      onViewInChat: (_) async => true,
      onDelete: (_) async => true,
    );

    // عنوان سطرين: اسم المرسل فوق، والعدّاد تحته (اسم المحادثة ليه
    // تستاته لوحده عشان الخط الافتراضي في التست عريض).
    expect(find.text('أنت'), findsOneWidget);
    expect(find.text('١ من ٢'), findsOneWidget);

    final double back = tester.getCenter(find.byTooltip('رجوع')).dx;
    final double star = tester.getCenter(find.byTooltip('تمييز بنجمة')).dx;
    final double rotate = tester.getCenter(find.byTooltip('تدوير')).dx;
    final double download = tester.getCenter(find.byTooltip('تحميل')).dx;
    final double more = tester.getCenter(find.byTooltip('خيارات')).dx;

    // RTL: الرجوع في أقصى اليمين.
    expect(back, greaterThan(300), reason: 'سهم الرجوع لازم يكون يمين');
    // والأربعة على الشمال بترتيب واتساب: نجمة، تدوير، تحميل، ⋮.
    expect(star, greaterThan(rotate));
    expect(rotate, greaterThan(download));
    expect(download, greaterThan(more));
    expect(star, lessThan(200), reason: 'الأيقونات كلها على الشمال');
  });

  testWidgets('اسم المحادثة الطويل بيتقص بنقط من غير قوس معلّق',
      (tester) async {
    // «وصف المعان (أنت)» مع ellipsis افتراضي كان بيطلع «وصف المعان (…»
    // بقوس فاتح لوحده.
    await pump(
      tester,
      size: const Size(800, 900),
      chatTitle: 'وصف المعان (أنت) ومحادثة تانية طويلة أوي على الشريط',
    );
    final Text title =
        tester.widget<Text>(find.textContaining('وصف المعان').first);
    expect(title.data, endsWith('…'));
    expect(title.data!.endsWith('(…'), isFalse);
    expect(title.maxLines, 1);
    // العدّاد لسه ظاهر زي ما هو.
    expect(find.text('١ من ٢'), findsOneWidget);
  });

  testWidgets('اسم محادثة قصير بيظهر كامل', (tester) async {
    await pump(tester, size: const Size(800, 900), chatTitle: 'وصف المعان');
    expect(find.text('وصف المعان'), findsOneWidget);
  });

  testWidgets('قائمة ⋮: الأفعال اللي ليها مسار بس', (tester) async {
    await pump(
      tester,
      onStar: (_) async => true,
      onEdit: (_) async => true,
      onViewInChat: (_) async => true,
      onDelete: (_) async => true,
    );

    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();

    expect(find.text('تعديل'), findsOneWidget);
    expect(find.text('مشاركة'), findsOneWidget);
    expect(find.text('التمييز بنجمة'), findsOneWidget);
    expect(find.text('عرض في الدردشة'), findsOneWidget);
    expect(find.text('حذف'), findsOneWidget);
    // «إنشاء ملصق» بقى ليه مسار حقيقي (محرّر قص + حفظ في «ملصقاتي»).
    expect(find.text('إنشاء ملصق'), findsOneWidget);
    // اللي ملهوش مسار في التطبيق ما بيتبنيش أصلًا.
    expect(find.textContaining('Meta AI'), findsNothing);
    expect(find.text('المزيد'), findsNothing);
  });

  testWidgets('من غير كول-باكات القائمة فيها مشاركة بس', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();

    expect(find.text('مشاركة'), findsOneWidget);
    expect(find.text('تعديل'), findsNothing);
    expect(find.text('التمييز بنجمة'), findsNothing);
    expect(find.text('عرض في الدردشة'), findsNothing);
    expect(find.text('حذف'), findsNothing);
  });

  testWidgets('النجمة بتتقلب وبتتحدّث من onStar', (tester) async {
    var calls = 0;
    await pump(tester, onStar: (_) async {
      calls++;
      return true;
    });

    expect(find.byIcon(Icons.star_border_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('تمييز بنجمة'));
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    expect(find.byTooltip('إزالة التمييز'), findsOneWidget);
  });

  testWidgets('النجمة المالية بتيجي من isStarred', (tester) async {
    await pump(
      tester,
      onStar: (_) async => true,
      isStarred: (_) => true,
    );
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  testWidgets('تدوير بيرسم ربع لفة', (tester) async {
    await pump(tester);
    RotatedBox box() => tester.widget<RotatedBox>(
          find.byType(RotatedBox).first,
        );
    expect(box().quarterTurns, 0);
    await tester.tap(find.byTooltip('تدوير'));
    await tester.pumpAndSettle();
    expect(box().quarterTurns, 1);
  });

  testWidgets('التحميل بيعرض سبينر لحد ما يخلص', (tester) async {
    final Completer<bool> pending = Completer<bool>();
    await pump(tester, onSave: (_, __) => pending.future);

    await tester.tap(find.byTooltip('تحميل'));
    await tester.pump();

    expect(find.byTooltip('تحميل'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pending.complete(true);
    await tester.pumpAndSettle();
    expect(find.byTooltip('تحميل'), findsOneWidget);
  });

  testWidgets('شريط التفاعل: رد + 👍 + ❤️ وبيوصلوا للكول-باكات',
      (tester) async {
    final List<String> reacted = <String>[];
    final List<String> replied = <String>[];
    await pump(
      tester,
      onReact: (ChatMessage m, String emoji) async {
        reacted.add('${m.id}:$emoji');
        return true;
      },
      onReply: (ChatMessage m) => replied.add(m.id),
    );

    expect(find.text('رد'), findsOneWidget);
    expect(find.text('👍'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('viewer-reply')));
    await tester.pumpAndSettle();
    expect(replied, <String>['m0']);

    await tester.tap(find.byKey(const ValueKey<String>('viewer-react-👍')));
    await tester.pumpAndSettle();
    expect(reacted, <String>['m0:👍']);
    expect(find.byKey(const ValueKey<String>('viewer-my-reaction')),
        findsOneWidget);
  });

  testWidgets('منتقي الإيموجي بيفتح بسبعة إيموجي', (tester) async {
    await pump(tester, onReact: (_, __) async => true);
    expect(find.byKey(const ValueKey<String>('viewer-picker')), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('viewer-emoji')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('viewer-picker')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('viewer-pick-😂')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('viewer-picker')), findsNothing);
  });
}
