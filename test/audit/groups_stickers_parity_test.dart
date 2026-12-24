// تدقيق سلوك: الجروبات والملصقات — كل مسار من الواجهة الحقيقية، والدليل
// إما نداء راح للريبو أو حاجة المستخدم شايفها.
//
// فخاخ (نفس اللي في تدقيق الشات/الميديا):
//  • التوست بيعوم فوق آخر رسالة وبيمنع الضغط المطول — استنى ٥ ثواني.
//  • فقاعة الصورة بتجدول فريمات، فـpumpAndSettle بيضرب timeout عليها.
//  • قائمة الرسالة ليها قفل ٥٠٠ms بالساعة الحقيقية بين فتحين.
//
// بيتشغل بـ: flutter test test/audit/groups_stickers_parity_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_name_screen.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/features/chat/sticker_pack_preview_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<void> _idle(WidgetTester tester, {int frames = 10}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// بيفتح شاشة معلومات المجموعة على تاب «الأعضاء».
Future<FakeRepository> _openInfo(
  WidgetTester tester, {
  ChatSummary? chat,
}) async {
  final ChatSummary group = chat ?? groupChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[group],
    messages: <String, List<ChatMessage>>{group.id: <ChatMessage>[]},
  );
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(GroupInfoScreen(
    repository: repo,
    chat: group,
    me: repo.me,
  )));
  await tester.pumpAndSettle();
  return repo;
}

/// بيفتح الشات (جروب أو فردي) على رسالة واحدة.
Future<FakeRepository> _openChat(
  WidgetTester tester, {
  ChatSummary? chat,
  List<ChatMessage>? messages,
}) async {
  final ChatSummary c = chat ?? groupChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[c],
    messages: <String, List<ChatMessage>>{
      c.id: messages ??
          <ChatMessage>[
            message(id: 'm1', chatId: c.id, seq: 1, content: 'كلام سارة', senderId: 'friend'),
          ],
    },
  );
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(
    ChatScreen(repository: repo, me: repo.me, chat: c),
  ));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
  final Finder hint = find.text('فهمت');
  if (hint.evaluate().isNotEmpty) {
    await tester.tap(hint.first);
    await tester.pumpAndSettle();
  }
  return repo;
}

/// سباي صغير حوالين الريبو المزيّف: بيسجّل الأعضاء اللي راحوا لنداء الإنشاء،
/// لأن النداء بيبعت الاسم والأعضاء في نفس الـRPC.
class _GroupSpyRepository extends FakeRepository {
  String? createdTitle;
  List<String>? createdMembers;

  @override
  Future<String> createGroupChat(String title, List<String> memberUids) async {
    createdTitle = title;
    createdMembers = List<String>.from(memberUids);
    return super.createGroupChat(title, memberUids);
  }
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3G|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ───────────────────────────── الجروبات ─────────────────────────────

  testWidgets('معلومات المجموعة: الأعضاء بأدوارهم', (tester) async {
    await _openInfo(tester);
    expect(find.text('الأعضاء'), findsOneWidget, reason: 'تاب الأعضاء مش موجود');
    expect(find.text('سارة'), findsWidgets, reason: 'عضو المجموعة مش ظاهر');
    expect(find.text('عبدالله'), findsWidgets, reason: 'أنا مش ظاهر في الأعضاء');
    _verdict('أعضاء المجموعة', 'شغال', 'الأعضاء بأدوارهم');
  });

  testWidgets('ترقية عضو لأدمن: setMemberRole', (tester) async {
    final repo = await _openInfo(tester);
    // قايمة العضو: ⋮ جوه صف «سارة».
    final Finder row = find.ancestor(
      of: find.text('سارة').first,
      matching: find.byType(Row),
    );
    await tester.tap(find.descendant(of: row.first, matching: find.byIcon(Icons.more_vert)).first);
    await _idle(tester);
    expect(find.text('خليه أدمن'), findsOneWidget,
        reason: 'بند الترقية مش في قايمة العضو');
    await tester.tap(find.text('خليه أدمن'));
    await _idle(tester, frames: 12);
    expect(repo.calls.where((c) => c == 'setMemberRole:friend:admin'),
        isNotEmpty,
        reason: 'الترقية مانادتش setMemberRole');
    _verdict('ترقية لأدمن', 'شغال', 'setMemberRole:friend:admin');
  });

  testWidgets('إنزال أدمن لعضو: setMemberRole', (tester) async {
    final ChatSummary group = groupChat();
    final ChatSummary withAdmin = ChatSummary(
      id: group.id,
      type: group.type,
      title: group.title,
      myRole: group.myRole,
      seq: group.seq,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.admin,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: group.lastMessageText,
      lastMessageAt: group.lastMessageAt,
    );
    final repo = await _openInfo(tester, chat: withAdmin);
    final Finder row = find.ancestor(
      of: find.text('سارة').first,
      matching: find.byType(Row),
    );
    await tester.tap(find.descendant(of: row.first, matching: find.byIcon(Icons.more_vert)).first);
    await _idle(tester);
    expect(find.text('خليه عضو'), findsOneWidget,
        reason: 'بند الإنزال مش في القايمة');
    await tester.tap(find.text('خليه عضو'));
    await _idle(tester, frames: 12);
    expect(repo.calls.where((c) => c == 'setMemberRole:friend:member'),
        isNotEmpty);
    _verdict('إنزال أدمن', 'شغال', 'setMemberRole:friend:member');
  });

  testWidgets('خليه قارئ: setMemberRole reader', (tester) async {
    final repo = await _openInfo(tester);
    final Finder row = find.ancestor(
      of: find.text('سارة').first,
      matching: find.byType(Row),
    );
    await tester.tap(find.descendant(of: row.first, matching: find.byIcon(Icons.more_vert)).first);
    await _idle(tester);
    await tester.tap(find.text('خليه قارئ (يقرأ بس)'));
    await _idle(tester, frames: 12);
    expect(repo.calls.where((c) => c == 'setMemberRole:friend:reader'),
        isNotEmpty);
    _verdict('خليه قارئ', 'شغال', 'setMemberRole:friend:reader');
  });

  testWidgets('شيله من المجموعة: بيسأل وبعدها removeMember', (tester) async {
    final repo = await _openInfo(tester);
    final Finder row = find.ancestor(
      of: find.text('سارة').first,
      matching: find.byType(Row),
    );
    await tester.tap(find.descendant(of: row.first, matching: find.byIcon(Icons.more_vert)).first);
    await _idle(tester);
    await tester.tap(find.text('شيله من المجموعة'));
    await _idle(tester);
    expect(find.textContaining('تشيل سارة'), findsOneWidget,
        reason: 'مفيش تأكيد قبل الإزالة');
    await tester.tap(find.text('شيله'));
    await _idle(tester, frames: 12);
    expect(repo.calls.where((c) => c == 'removeMember:friend'), isNotEmpty,
        reason: 'الإزالة مانادتش removeMember');
    _verdict('إزالة عضو', 'شغال', 'تأكيد + removeMember:friend');
  });

  testWidgets('أضف عضو: باليوزرنيم وبعدها addMember', (tester) async {
    // مجموعة مش فيها «سارة»: الريبو بيرجّعها من findByUsername، فلو كانت
    // عضو أصلًا الشاشة هتقول «موجود بالفعل» ومش هتضيف.
    final ChatSummary group = groupChat();
    final ChatSummary withoutSara = ChatSummary(
      id: group.id,
      type: group.type,
      title: group.title,
      myRole: group.myRole,
      seq: group.seq,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'u3',
            role: ChatRole.member,
            username: 'omar',
            displayName: 'عمر'),
      ],
      lastMessageText: group.lastMessageText,
      lastMessageAt: group.lastMessageAt,
    );
    final repo = await _openInfo(tester, chat: withoutSara);
    await tester.tap(find.text('أضف عضو'));
    await _idle(tester);
    expect(find.text('اسم المستخدم'), findsWidgets,
        reason: 'حوار الإضافة مافتحش');
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ).first,
      'omar',
    );
    await tester.pump();
    await tester.tap(find.text('ضيف'));
    await _idle(tester, frames: 14);
    expect(repo.calls.where((c) => c.startsWith('findByUsername:omar')),
        isNotEmpty,
        reason: 'الإضافة مادوّرتش على المستخدم');
    expect(repo.calls.where((c) => c.startsWith('addMember')), isNotEmpty,
        reason: 'الإضافة مانادتش addMember');
    _verdict('إضافة عضو', 'شغال', 'findByUsername + addMember');
  });

  testWidgets('تعديل اسم المجموعة: renameChat', (tester) async {
    final repo = await _openInfo(tester);
    await tester.tap(find.byTooltip('المزيد'));
    await _idle(tester);
    expect(find.text('تعديل الاسم'), findsOneWidget);
    await tester.tap(find.text('تعديل الاسم'));
    await _idle(tester, frames: 12);
    expect(find.byType(GroupNameScreen), findsOneWidget,
        reason: 'شاشة اسم المجموعة مافتحتش');
    await tester.enterText(find.byType(TextField).first, 'الشلة الكبيرة');
    await tester.pump();
    // زر الحفظ في شاشة الاسم اسمه «موافق».
    final Finder save = find.text('موافق');
    expect(save, findsWidgets, reason: 'مفيش زر حفظ في شاشة الاسم');
    await tester.tap(save.last);
    await _idle(tester, frames: 14);
    expect(
      repo.calls.where((c) => c.startsWith('renameChat:group-1')),
      isNotEmpty,
      reason: 'تغيير الاسم ماناداش renameChat',
    );
    _verdict('تعديل الاسم', 'شغال', 'renameChat');
  });

  testWidgets('تعديل الوصف: setChatDescription', (tester) async {
    final repo = await _openInfo(tester);
    await tester.tap(find.byTooltip('المزيد'));
    await _idle(tester);
    await tester.tap(find.text('تعديل الوصف'));
    await _idle(tester);
    expect(find.text('وصف المجموعة'), findsWidgets,
        reason: 'حوار الوصف مافتحش');
    await tester.enterText(find.byType(TextField).first, 'وصف جديد');
    await tester.pump();
    await tester.tap(find.text('حفظ').last);
    await _idle(tester, frames: 12);
    expect(repo.calls.where((c) => c.startsWith('setChatDescription')),
        isNotEmpty,
        reason: 'الوصف ماناداش setChatDescription');
    _verdict('تعديل الوصف', 'شغال', 'setChatDescription');
  });

  testWidgets('مغادرة المجموعة: بيسأل وبعدها leaveChat', (tester) async {
    // أدمن تاني موجود: من غيره الشاشة بتقفل المغادرة (وده سلوك صح،
    // وبنقيسه في تست تاني).
    final ChatSummary group = groupChat();
    final ChatSummary twoAdmins = ChatSummary(
      id: group.id,
      type: group.type,
      title: group.title,
      myRole: ChatRole.admin,
      seq: group.seq,
      // فيه مالك غيري: القاعدة في الداتابيز بتمنع المالك الوحيد من الخروج.
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.admin,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.owner,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: group.lastMessageText,
      lastMessageAt: group.lastMessageAt,
    );
    final repo = await _openInfo(tester, chat: twoAdmins);
    await tester.tap(find.text('الإعدادات'));
    await _idle(tester);
    final Finder leave = find.text('مغادرة المجموعة');
    expect(leave, findsOneWidget, reason: 'صف المغادرة مش موجود');
    await tester.ensureVisible(leave);
    await tester.pumpAndSettle();
    await tester.tap(leave);
    await _idle(tester);
    expect(find.text('تخرج من المجموعة؟'), findsOneWidget,
        reason: 'مفيش تأكيد قبل المغادرة');
    await tester.tap(find.text('اخرج'));
    await _idle(tester, frames: 14);
    expect(repo.calls.where((c) => c == 'leaveChat:group-1'), isNotEmpty,
        reason: 'المغادرة مانادتش leaveChat');
    _verdict('مغادرة المجموعة', 'شغال', 'تأكيد + leaveChat');
  });

  testWidgets('الأدمن الوحيد: المغادرة مقفولة ومكتوب السبب', (tester) async {
    final repo = await _openInfo(tester);
    await tester.tap(find.text('الإعدادات'));
    await _idle(tester);
    final Finder leave = find.text('مغادرة المجموعة');
    expect(leave, findsOneWidget);
    await tester.ensureVisible(leave);
    await tester.pumpAndSettle();
    expect(find.textContaining('انت الأدمن الوحيد'), findsOneWidget,
        reason: 'مفيش سبب مكتوب ليه المغادرة مقفولة');
    await tester.tap(leave);
    await _idle(tester);
    expect(find.text('تخرج من المجموعة؟'), findsNothing,
        reason: 'الأدمن الوحيد قدر يفتح تأكيد المغادرة');
    expect(repo.calls.where((c) => c == 'leaveChat:group-1'), isEmpty);
    _verdict('الأدمن الوحيد', 'شغال', 'المغادرة مقفولة وسببها مكتوب');
  });

  testWidgets('قارئ في المجموعة: الكومبوزر مقفول برسالة واضحة', (tester) async {
    final ChatSummary group = groupChat();
    final ChatSummary reader = ChatSummary(
      id: group.id,
      type: group.type,
      title: group.title,
      myRole: ChatRole.reader,
      seq: group.seq,
      members: group.members,
      lastMessageText: group.lastMessageText,
      lastMessageAt: group.lastMessageAt,
    );
    final repo = await _openChat(tester, chat: reader);
    expect(find.byType(TextField), findsNothing,
        reason: 'القارئ عنده مربع كتابة');
    expect(find.textContaining('قارئ'), findsWidgets,
        reason: 'مفيش رسالة بتقول للقارئ إنه يقرأ بس');
    expect(repo.calls.where((c) => c.startsWith('sendMessage')), isEmpty);
    _verdict('قارئ في مجموعة', 'شغال', 'الكومبوزر مقفول + رسالة واضحة');
  });

  testWidgets('رد خاص في جروب: الرد يتمربط بالرسالة', (tester) async {
    final repo = await _openChat(tester);
    final Rect r = tester.getRect(find.text('كلام سارة').first);
    await tester.longPressAt(Offset(r.left + 6, r.top + 4));
    await _idle(tester);
    // «رد خاص» مش في شريط الأيقونات — بيتفتح من «⋮».
    expect(await openMessageOverflow(tester), isTrue,
        reason: 'قايمة «⋮» مافتحتش');
    expect(find.text('رد خاص'), findsWidgets,
        reason: '«رد خاص» مش في قايمة رسالة الجروب');
    await tester.tap(find.text('رد خاص'));
    await _idle(tester);
    expect(find.text('رد على سارة'), findsOneWidget,
        reason: 'بانر الرد الخاص ماظهرش');
    await tester.enterText(find.byType(TextField).first, 'رد خاص');
    await _idle(tester);
    await tester.tap(find.byIcon(Icons.send_rounded).first);
    await _idle(tester, frames: 12);
    expect(repo.sent, hasLength(1), reason: 'الرد الخاص مابعتش');
    expect(repo.sent.single.replyTo, 'm1',
        reason: 'الرد الخاص مش مربوط بالرسالة');
    _verdict('رد خاص', 'شغال', 'replyTo=m1');
  });

  // ───────────────────────────── الملصقات ─────────────────────────────

  testWidgets('لوحة الملصقات: تابات وبحث', (tester) async {
    await _openChat(tester, chat: directChat());
    await tester.tap(find.byTooltip('ملصقات وإيموجي').first);
    await tester.pumpAndSettle();
    // تابات اللوحة: ملصقات / إيموجي / إدارة.
    expect(find.byKey(const ValueKey<String>('sticker_tab_emoji')),
        findsOneWidget,
        reason: 'تاب الإيموجي مش موجود');
    await tester.tap(find.byKey(const ValueKey<String>('sticker_tab_emoji')));
    await tester.pumpAndSettle();
    expect(find.text('❤️'), findsWidgets, reason: 'شبكة الإيموجي فاضية');
    _verdict('لوحة الملصقات', 'شغال', 'تابات + شبكة إيموجي');
  });

  testWidgets('الملصقات: الباكات المدمجة بتظهر والملصق بيتبعت', (tester) async {
    final repo = await _openChat(tester, chat: directChat());
    await tester.tap(find.byTooltip('ملصقات وإيموجي').first);
    await tester.pumpAndSettle();
    final Finder tiles = find.byWidgetPredicate((Widget w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'));
    expect(tiles, findsWidgets,
        reason: 'لوحة الملصقات فتحت من غير أي ملصق مدمج');
    await tester.tap(tiles.first);
    await _idle(tester, frames: 12);
    expect(repo.sent, hasLength(1), reason: 'الملصق مابعتش');
    expect(repo.sent.single.type, 'sticker');
    _verdict('إرسال ملصق', 'شغال', 'sendMessage نوع sticker');
  });

  // ─────────────────────── مسارات إضافية للجروبات ───────────────────────

  testWidgets('إنشاء مجموعة: اختيار عضو + اسم + createGroupChat',
      (tester) async {
    final _GroupSpyRepository repo = _GroupSpyRepository();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(Builder(
      builder: (BuildContext context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NewGroupScreen(
                  repository: repo,
                  me: repo.me,
                  contactsLoader: (_) async => const <ContactMatch>[],
                  initialMembers: const <ChatMemberInfo>[
                    ChatMemberInfo(
                        userId: 'friend',
                        role: ChatRole.member,
                        username: 'sara',
                        displayName: 'سارة'),
                  ],
                ),
              ),
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    // خطوة الأعضاء: العضو الجاي من «مجموعة مشابهة» مختار جاهز.
    expect(find.text('التالي (1)'), findsOneWidget,
        reason: 'عضو البداية مش محسوب في شريط «التالي»');
    await tester.tap(find.text('التالي (1)'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'الجروب الجديد');
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المجموعة'));
    await tester.pumpAndSettle();

    expect(repo.createdTitle, 'الجروب الجديد',
        reason: 'الإنشاء ماوصلش للريبو');
    expect(repo.createdMembers, <String>['friend'],
        reason: 'العضو المختار ماراحش مع نداء الإنشاء');
    _verdict('إنشاء مجموعة', 'شغال',
        'createGroupChat(الاسم + [friend]) وبيعرض ChatSummary مجموعة');
  });

  testWidgets('إنشاء مجموعة مشابهة: بيفتح شاشة الإنشاء بالأعضاء',
      (tester) async {
    await _openInfo(tester);
    await tester.tap(find.byKey(const Key('group-info-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء مجموعة مشابهة'));
    await tester.pumpAndSettle();
    expect(find.byType(NewGroupScreen), findsOneWidget,
        reason: 'صف «إنشاء مجموعة مشابهة» مافتحش شاشة الإنشاء');
    // الأعضاء الحاليين (من غيري) بيبدأوا مختارين.
    expect(find.text('التالي (1)'), findsOneWidget,
        reason: 'أعضاء المجموعة الحالية ماراحوش لشاشة الإنشاء');
    _verdict('إنشاء مجموعة مشابهة', 'شغال',
        'NewGroupScreen بالأعضاء الحاليين مختارين');
  });

  testWidgets('ضغط مطوّل على ملصق: الشيت و«عرض حزمة الملصقات»',
      (tester) async {
    await _openChat(tester, chat: directChat());
    await tester.tap(find.byTooltip('ملصقات وإيموجي').first);
    await tester.pumpAndSettle();
    final Finder tiles = find.byWidgetPredicate((Widget w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'));
    expect(tiles, findsWidgets, reason: 'مفيش ملصقات في اللوحة');
    await tester.longPress(tiles.first);
    await tester.pumpAndSettle();
    expect(find.text('عرض حزمة الملصقات'), findsOneWidget,
        reason: 'شيت إجراءات الملصق مافتحش');
    await tester.tap(find.text('عرض حزمة الملصقات'));
    await tester.pumpAndSettle();
    expect(find.byType(StickerPackPreviewScreen), findsOneWidget,
        reason: 'شاشة الحزمة مافتحتش');
    expect(find.byType(GridView), findsWidgets,
        reason: 'شبكة ملصقات الحزمة فاضية');
    _verdict('ضغط مطوّل على ملصق', 'شغال', 'شيت + عرض الحزمة');
  });
}
