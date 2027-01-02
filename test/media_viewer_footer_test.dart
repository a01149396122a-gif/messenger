import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/tokens.dart';

/// الشريط السفلي للعارض بقى شريط تفاعل زي الفيديو المرجعي: قرص مستدير
/// بلون سطح التطبيق بنص شفافية (`#80111b21` في الـAPK) فيه «رد» و👍 ❤️ —
/// بدل زرّي «حفظ على الجهاز» و«مشاركة» اللي اتنقلوا لأيقونة التحميل
/// وقائمة ⋮.
void main() {
  // شريط التفاعل بيشتغل على رسالة حقيقية (الرد/التفاعل بيرجعوا للشات)،
  // فالعنصر لازم يكون شايل مرجع الرسالة.
  final ChatMessage message = ChatMessage(
    id: 'm1',
    chatId: 'chat-1',
    seq: 1,
    senderId: 'friend',
    content: '',
    type: 'image',
    createdAt: DateTime(2026, 12, 20),
  );
  final MediaViewerItem item =
      MediaViewerItem(path: 'chat-media/m1', message: message);

  testWidgets('قرص التفاعل: خلفية سطح بنص شفافية + استدارة 24 + «رد»',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: MediaViewer(
          items: <MediaViewerItem>[item],
          initialIndex: 0,
          resolveFile: (_) async => null,
          onReact: (_, __) async => true,
          onReply: (_) {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final AppColors colors = AppTheme.dark().extension<AppColors>()!;
    final Container bar = tester
        .widgetList<Container>(find.byType(Container))
        .firstWhere((Container c) {
      final Decoration? d = c.decoration;
      return d is BoxDecoration &&
          // القرص بقى خلفية `card` معتمة (كان `surface` بشفافية ٥٠٪ قبل
          // ما الشريط يتحوّل لقرص واحد فيه «رد» + إيموجي).
          d.color == colors.card &&
          d.borderRadius == BorderRadius.circular(Radii.r24);
    });

    expect(bar.margin, const EdgeInsetsDirectional.only(
      start: Space.u12,
      end: Space.u12,
      bottom: Space.u12,
    ));
    expect(find.text('رد'), findsOneWidget);
    expect(find.text('👍'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);
  });
}
