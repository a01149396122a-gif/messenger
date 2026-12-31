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
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/group_name_screen.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/features/chat/sticker_pack_preview_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/features/report/report_screen.dart';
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

/// نفس `_openInfo` بس بشاشة أطول: تاب الإعدادات فيه صفوف تحت بعضها،
/// والشاشة القصيرة بتخلي آخر صفوف بره الشاشة.
Future<FakeRepository> _openInfoTall(
  WidgetTester tester, {
  ChatSummary? chat,
}) async {
  final ChatSummary group = chat ?? groupChat();
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[group],
    messages: <String, List<ChatMessage>>{group.id: <ChatMessage>[]},
  );
  tester.view.physicalSize = const Size(412, 1700);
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

/// بيفتح تاب «الإعدادات» جوه معلومات المجموعة.
Future<void> _openSettingsTab(WidgetTester tester) async {
  await tester.tap(find.descendant(
    of: find.byType(TabBar),
    matching: find.text('الإعدادات'),
  ));
  await tester.pumpAndSettle();
}

/// مخزن ملصقات مزيّف: بيرجّع حزمة المستخدم ويسجّل النداءات.
class _FakeStickerStore extends StickerStore {
  _FakeStickerStore(this._packs);

  final List<StickerPack> _packs;
  final List<String> deleted = <String>[];

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];

  @override
  Future<void> deleteSticker(String stickerId) async {
    deleted.add(stickerId);
    for (final pack in _packs) {
      pack.stickers.removeWhere((StickerItem s) => s.id == stickerId);
    }
  }
}

/// مجموعة بدوري أنا وإعداد «من يقدر يبعت» اللي أنا محتاجه.
ChatSummary _groupAs(ChatRole role, {String? sendPermission}) => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: role,
      seq: 2,
      sendPermission: sendPermission,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: role,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: role == ChatRole.member ? ChatRole.admin : ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'أهلاً',
      lastMessageAt: DateTime.now(),
    );

StickerPack _userPack(String id, String name, int count) => StickerPack(
      id: id,
      name: name,
      stickers: <StickerItem>[
        for (var i = 0; i < count; i++)
          StickerItem(id: '$id-$i', path: 'https://example.invalid/$id-$i.webp'),
      ],
    );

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
    expect(find.text('خليه مشرف'), findsOneWidget,
        reason: 'بند الترقية مش في قايمة العضو');
    await tester.tap(find.text('خليه مشرف'));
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
    await tester.tap(find.text('ضيف عضو'));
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
    await tester.tap(find.text('خروج'));
    await _idle(tester, frames: 14);
    expect(repo.calls.where((c) => c == 'leaveChat:group-1'), isNotEmpty,
        reason: 'المغادرة مانادتش leaveChat');
    _verdict('مغادرة المجموعة', 'شغال', 'تأكيد + leaveChat');
  });

  testWidgets('العضو الوحيد في المجموعة: المغادرة مقفولة ومكتوب السبب',
      (tester) async {
    // القاعدة الحالية (group_info_screen.dart:928):
    //   canLeave = !(onlyMember && _isOwner)
    // يعني المالك اللي معاه أعضاء **يقدر** يغادر (زي واتساب)، والمقفول
    // هو الحالة اللي مفيش حد تسلّمه الملكية: عضو واحد بس وهو المالك.
    final ChatSummary solo = ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.owner,
      seq: 2,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
      ],
      lastMessageText: 'أهلاً',
      lastMessageAt: DateTime.now(),
    );
    final repo = await _openInfo(tester, chat: solo);
    await tester.tap(find.text('الإعدادات'));
    await _idle(tester);
    final Finder leave = find.text('مغادرة المجموعة');
    expect(leave, findsOneWidget);
    await tester.ensureVisible(leave);
    await tester.pumpAndSettle();
    expect(find.textContaining('انت الوحيد في المجموعة'), findsOneWidget,
        reason: 'مفيش سبب مكتوب ليه المغادرة مقفولة');
    await tester.tap(leave);
    await _idle(tester);
    expect(find.text('تخرج من المجموعة؟'), findsNothing,
        reason: 'العضو الوحيد قدر يفتح تأكيد المغادرة');
    expect(repo.calls.where((c) => c == 'leaveChat:group-1'), isEmpty);
    _verdict('العضو الوحيد', 'شغال', 'المغادرة مقفولة وسببها مكتوب');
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

  testWidgets('رد خاص: متشال من القايمة لحد ما الفلترة تتعمل', (tester) async {
    final repo = await _openChat(tester);
    final Rect r = tester.getRect(find.text('كلام سارة').first);
    await tester.longPressAt(Offset(r.left + 6, r.top + 4));
    await _idle(tester);
    expect(await openMessageOverflow(tester), isTrue,
        reason: 'قايمة «⋮» مافتحتش');
    // «رد خاص» اتشال عن قصد (message_context_overlay.dart:107): الكود كان
    // بيكتب private_to في الميتاداتا ومفيش حاجة بتقراه، فالرد كان بيظهر لكل
    // أعضاء الجروب والمستخدم فاكر إنه خاص. الاختبار بيحرس القرار: البند
    // ميرجعش قبل ما تتعمل فلترة على مستوى الاستعلام/RLS.
    expect(find.text('رد خاص'), findsNothing,
        reason: '«رد خاص» رجع القايمة من غير فلترة — الرد مش خاص فعلاً');
    expect(repo.sent, isEmpty, reason: 'مفيش رسالة تتبعت من مسار ملغي');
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
    // أول قسم في اللوحة «الوجوه» (emoji_panel.dart:38) — القلب في قسم
    // لاحق مش مبني على طول. التأكيد على أول إيموجي ظاهر بيثبت إن
    // الشبكة اتبنت فعلًا.
    expect(find.text('الوجوه'), findsWidgets, reason: 'أقسام الإيموجي مش موجودة');
    expect(find.text('😀'), findsWidgets, reason: 'شبكة الإيموجي فاضية');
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
    // الزرار بقى دايرة فيها السهم والعدد (`new-group-next`).
    expect(
      find.descendant(
        of: find.byKey(const Key('new-group-next')),
        matching: find.text('1'),
      ),
      findsOneWidget,
      reason: 'عضو البداية مش محسوب في زرار «التالي»',
    );
    await tester.tap(find.byKey(const Key('new-group-next')));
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
    expect(
      find.descendant(
        of: find.byKey(const Key('new-group-next')),
        matching: find.text('1'),
      ),
      findsOneWidget,
      reason: 'أعضاء المجموعة الحالية ماراحوش لشاشة الإنشاء',
    );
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

  // ─────────────────── مسارات جديدة: إعدادات وأدوار وملصقات ───────────────────

  testWidgets('إشعارات المجموعة: الكتم بيتحفظ على السيرفر', (tester) async {
    final repo = await _openInfo(tester);
    await _openSettingsTab(tester);
    final Finder row = find.byKey(const ValueKey<String>('group_notifications_row'));
    expect(row, findsOneWidget, reason: 'صف «إشعارات المجموعة» مش موجود');
    expect(find.descendant(of: row, matching: find.text('مفعّلة')),
        findsOneWidget,
        reason: 'الحالة الابتدائية مش «مفعّلة»');
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mute_option_٨ ساعات')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatMute:group-1'),
        reason: 'الكتم ماناداش setChatMute');
    expect(find.descendant(of: row, matching: find.text('مكتومة ٨ ساعات')),
        findsOneWidget,
        reason: 'الصف مابيّنش إن المجموعة اتكتمت');
    _verdict('إشعارات المجموعة', 'شغال', 'setChatMute + الصف بيقول «مكتومة ٨ ساعات»');
  });

  testWidgets('من يقدر يبعت: الصف للمشرف والاختيار بيتحفظ', (tester) async {
    final ChatSummary withPerm =
        _groupAs(ChatRole.owner, sendPermission: ChatSendPermission.all);
    final repo = await _openInfo(tester, chat: withPerm);
    await _openSettingsTab(tester);
    final Finder row =
        find.byKey(const ValueKey<String>('group_send_permission_row'));
    expect(row, findsOneWidget,
        reason: 'صف «من يقدر يبعت» مش ظاهر للمشرف مع إن العمود موجود');
    expect(find.descendant(of: row, matching: find.text('كل المشاركين')),
        findsOneWidget,
        reason: 'القيمة الحالية مش معروضة');
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('send_permission_admins')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatSendPermission:group-1:admins'),
        reason: 'الاختيار ماناداش setChatSendPermission');
    expect(find.descendant(of: row, matching: find.text('المشرفين فقط')),
        findsOneWidget,
        reason: 'الصف مابيّنش القيمة الجديدة');
    _verdict('من يقدر يبعت', 'شغال', 'setChatSendPermission:admins + الصف بيتحدّث');
  });

  testWidgets('من يقدر يبعت: مش بيظهر لغير المشرف', (tester) async {
    await _openInfo(
        tester,
        chat: _groupAs(ChatRole.member,
            sendPermission: ChatSendPermission.all));
    await _openSettingsTab(tester);
    expect(find.byKey(const ValueKey<String>('group_send_permission_row')),
        findsNothing,
        reason: 'عضو عادي شايف إعداد مش قادر يغيّره');
    _verdict('من يقدر يبعت (عضو عادي)', 'شغال', 'الصف متخفي لغير المشرف');
  });

  testWidgets('قفل الكومبوزر للأعضاء لما «المشرفين فقط»', (tester) async {
    await _openChat(
        tester,
        chat: _groupAs(ChatRole.member,
            sendPermission: ChatSendPermission.admins));
    expect(find.text('المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.'),
        findsOneWidget,
        reason: 'مفيش سطر بيقول للعضو ليه الكومبوزر مقفول');
    expect(find.byType(TextField), findsNothing,
        reason: 'العضو لسه عنده كومبوزر يكتب فيه');

    // نفس المجموعة وأنا مشرف: الكومبوزر رجع.
    await _openChat(
        tester,
        chat: _groupAs(ChatRole.admin,
            sendPermission: ChatSendPermission.admins));
    expect(find.text('المشرفين بس اللي يقدروا يبعتوا في المجموعة دي.'),
        findsNothing,
        reason: 'المشرف كمان مقفول عليه');
    expect(find.byType(TextField), findsWidgets,
        reason: 'المشرف مالوش كومبوزر');
    _verdict('قفل الكومبوزر للأعضاء', 'شغال',
        'عضو مقفول برسالة واضحة، مشرف بيكتب');
  });

  testWidgets('إزالة ملصق: تأكيد → deleteSticker → بيختفي', (tester) async {
    final store = _FakeStickerStore(<StickerPack>[_userPack('pack-a', 'حزمة أ', 2)]);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(Scaffold(body: StickerPickerSheet(store: store))));
    await _idle(tester, frames: 8);
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    await _idle(tester, frames: 6);
    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')));
    await _idle(tester, frames: 10);
    expect(find.byKey(const Key('sticker-action-delete')), findsOneWidget,
        reason: 'صف «إزالة» مش في شيت الملصق');
    await tester.tap(find.byKey(const Key('sticker-action-delete')));
    await _idle(tester, frames: 10);
    expect(find.text('تشيل الملصق؟'), findsOneWidget,
        reason: 'مفيش تأكيد قبل الإزالة');
    await tester.tap(find.text('شيله'));
    await _idle(tester, frames: 10);
    expect(store.deleted, <String>['pack-a-0'],
        reason: 'الإزالة مانادتش deleteSticker');
    expect(find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')),
        findsNothing,
        reason: 'الملصق لسه في الشبكة بعد الإزالة');
    _verdict('إزالة ملصق', 'شغال', 'تأكيد + deleteSticker + اختفى من الشبكة');
  });

  testWidgets('الرسائل ذاتية الاختفاء: بتتحفظ على السيرفر', (tester) async {
    final repo = await _openInfoTall(tester);
    await _openSettingsTab(tester);
    final Finder row = find.text('الرسائل ذاتية الاختفاء');
    expect(row, findsOneWidget, reason: 'صف الاختفاء مش موجود');
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.text('٧ أيام').last);
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatDisappearing:group-1:604800'),
        reason: 'الاختفاء ماناداش setChatDisappearing');
    expect(find.text('٧ أيام'), findsOneWidget,
        reason: 'الصف مابيّنش المدة الجديدة');
    _verdict('الرسائل ذاتية الاختفاء', 'شغال',
        'setChatDisappearing:604800 + الصف بيتحدّث');
  });

  testWidgets('مسح محتوى الدردشة: تأكيد وبعدها clearChat', (tester) async {
    final repo = await _openInfoTall(tester);
    await _openSettingsTab(tester);
    await tester.tap(find.text('مسح محتوى الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('تمسح المحادثة؟'), findsOneWidget,
        reason: 'مفيش تأكيد قبل المسح');
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('clearChat:group-1'),
        reason: 'المسح ماناداش clearChat');
    _verdict('مسح محتوى الدردشة', 'شغال', 'تأكيد + clearChat:group-1');
  });

  testWidgets('إبلاغ عن المجموعة: بيفتح شاشة الإبلاغ', (tester) async {
    await _openInfoTall(tester);
    await _openSettingsTab(tester);
    await tester.tap(find.text('إبلاغ عن المجموعة'));
    await tester.pumpAndSettle();
    expect(find.byType(ReportScreen), findsOneWidget,
        reason: 'صف الإبلاغ مافتحش شاشة الإبلاغ');
    _verdict('إبلاغ عن المجموعة', 'شغال', 'بيفتح ReportScreen');
  });
}
