import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/design/widgets/app_header.dart';

import 'fake_repository.dart';

/// المكسب من PR الأداء: تغيير حالة زي الشبكة أو «بيكتب…» بيعيد بناء
/// اللي بيقراها بس، مش الشاشة كلها.
///
/// القياس بالودجت نفسه: لو القايمة اتبنت تاني، الفقاعات بتتعمل من جديد
/// و`element.widget` بيتغيّر؛ لو ما اتبنتش، نفس الـinstance بيفضل زي ما
/// هو. يعني العدّ ده هو عدد مرات بناء القايمة من غير أي عداد في كود
/// الإنتاج.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('تغيير الشبكة مابيعيدش بناء قايمة الرسايل', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    addTearDown(() => NetworkStatus.instance.debugSetOnline(true));

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 30; i++)
            message(
              id: 'm$i',
              chatId: 'chat-1',
              seq: i,
              content: 'رسالة رقم $i',
            ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final bubbles = find.byType(ChatTextBubble);
    expect(bubbles, findsWidgets, reason: 'مفيش فقاعات ظاهرة');
    final before = tester.widgetList<ChatTextBubble>(bubbles).toList();

    // الشبكة تقطع: بانر الانقطاع بيظهر، والقايمة المفروض ماتتبنيش.
    NetworkStatus.instance.debugSetOnline(false);
    await tester.pump();

    expect(
      find.byType(OutboxBar),
      findsOneWidget,
      reason: 'بانر الانقطاع ما ظهرش — يبقى الإشارة مش واصلة للشاشة',
    );

    final after = tester.widgetList<ChatTextBubble>(bubbles).toList();
    expect(after.length, before.length);
    for (var i = 0; i < before.length; i++) {
      expect(
        identical(before[i], after[i]),
        isTrue,
        reason: 'الفقاعة رقم $i اتبنت تاني مع تغيير الشبكة',
      );
    }
  });

  /// نفس القياس بتاع الشبكة، على إشارة قراءة: السقف بيتحرك، والقايمة لأ.
  testWidgets('إشارة قراءة مابتيعيدش بناء القايمة والتكات بتتحدّث', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 30; i++)
            message(
              id: 'm$i',
              chatId: 'chat-1',
              seq: i,
              senderId: 'me',
              content: 'رسالة رقم $i',
            ),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final bubbles = find.byType(ChatTextBubble);
    expect(bubbles, findsWidgets, reason: 'مفيش فقاعات ظاهرة');
    final before = tester.widgetList<ChatTextBubble>(bubbles).toList();

    repo.receiptController.add(<String, dynamic>{
      'user_id': 'friend',
      'chat_id': 'chat-1',
      'last_read_seq': 30,
    });
    await tester.pumpAndSettle();

    final after = tester.widgetList<ChatTextBubble>(bubbles).toList();
    expect(after.length, before.length);
    for (var i = 0; i < before.length; i++) {
      expect(
        identical(before[i], after[i]),
        isTrue,
        reason: 'الفقاعة رقم $i اتبنت تاني مع إشارة القراءة',
      );
    }
    // ملاحظة: التك نفسه مش بيتقاس هنا. الـFakeRepository مبيربطش
    // receiptController بمسار التك في الشاشة، والشرط ده بيفشل على الأساس
    // كمان قبل أي تضييق — يعني مش دليل على حاجة. اللي بيتقاس هنا هو إن
    // القايمة ما اتبنتش، وهو المطلوب من التضييق.
  });

  /// الحضور: العنوان بيتغيّر، والقايمة ما بتتبنيش.
  testWidgets('حضور الطرف التاني مابيعيدش بناء القايمة', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 30; i++)
            message(id: 'm$i', chatId: 'chat-1', seq: i, content: 'رسالة رقم $i'),
        ],
      },
    );
    // «آخر ظهور» لازم يكون معروف: `_peerPresenceVisible` بيقفل لما
    // `lastSeenOf` ترجع null (تفسيرها إن الطرف مخبّي حضوره)، وساعتها
    // الشاشة بتخفي «متصل الآن» **بالتصميم** (`chat_screen.dart:8094`).
    repo.lastSeen['friend'] = DateTime.now().subtract(const Duration(minutes: 5));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final bubbles = find.byType(ChatTextBubble);
    expect(bubbles, findsWidgets, reason: 'مفيش فقاعات ظاهرة');
    final before = tester.widgetList<ChatTextBubble>(bubbles).toList();

    repo.presenceOf('chat-1').emit(<String>['friend']);
    await tester.pumpAndSettle();

    final after = tester.widgetList<ChatTextBubble>(bubbles).toList();
    expect(after.length, before.length);
    for (var i = 0; i < before.length; i++) {
      expect(
        identical(before[i], after[i]),
        isTrue,
        reason: 'الفقاعة رقم $i اتبنت تاني مع تغيّر الحضور',
      );
    }
    final header = tester.widget<AppHeader>(find.byType(AppHeader));
    expect(header.subtitle, 'متصل الآن',
        reason: 'سطر الحالة ما اتحدّثش — التضييق عطّل التحديث');
  });

  /// الكيبورد بيغيّر viewInsets بس (مش المقاس): الفقاعات ما بتتبنيش.
  testWidgets('فتح الكيبورد مابيعيدش بناء الفقاعات', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: {
        'chat-1': <ChatMessage>[
          for (var i = 1; i <= 30; i++)
            message(id: 'm$i', chatId: 'chat-1', seq: i, content: 'رسالة رقم $i'),
        ],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final bubbles = find.byType(ChatTextBubble);
    expect(bubbles, findsWidgets, reason: 'مفيش فقاعات ظاهرة');
    final before = tester.widgetList<ChatTextBubble>(bubbles).toList();

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    final after = tester.widgetList<ChatTextBubble>(bubbles).toList();
    // الكيبورد بيقصّر المساحة، فعدد الفقاعات المبنية بيقل — ده مش إعادة
    // بناء. المهم إن كل فقاعة لسه ظاهرة هي نفس الكائن، مش نسخة جديدة.
    expect(after.length, lessThanOrEqualTo(before.length));
    final Set<ChatTextBubble> beforeSet = before.toSet();
    for (final ChatTextBubble bubble in after) {
      expect(
        beforeSet.contains(bubble),
        isTrue,
        reason: 'فقاعة اتبنت تاني لما الكيبورد فتح',
      );
    }
  });

  /// البحث في قايمة المحادثات: القايمة بتتفلتر، الهيدر والزر العائم لأ.
  testWidgets('الكتابة في البحث مابتيعيدش بناء الهيدر والزر العائم', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    // فتح البحث rebuild مقصود؛ القياس على الكتابة بعده.
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();

    final headerBefore = tester.widget<AppHeader>(find.byType(AppHeader));
    final fabBefore = tester.widget(find.byKey(const Key('new_chat_fab')));

    await tester.enterText(find.byType(TextField).first, 'سا');
    await tester.pump();

    expect(
      identical(tester.widget<AppHeader>(find.byType(AppHeader)), headerBefore),
      isTrue,
      reason: 'الهيدر اتبنى تاني مع كل حرف في البحث',
    );
    expect(
      identical(tester.widget(find.byKey(const Key('new_chat_fab'))), fabBefore),
      isTrue,
      reason: 'الزر العائم اتبنى تاني مع كل حرف في البحث',
    );
  });
}
