// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/auth/profile_setup_screen.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/permissions/permissions_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'fake_status_repository.dart';
import 'record_channel_mock.dart';

/// لقطات مراجعة التصميم: نفس الشاشات على المقاسات اللي بيشتكي منها
/// المستخدم — 320 (أصغر موبايل)، 412 (موبايل عادي)، 820 (تابلت/ويب) —
/// وبتكبير نص 1.3 عشان نتأكد إن مفيش حاجة بتطفح أو بتتكدس.
///
/// بيتشغل بـ:
///   flutter test test/design_pass_shots_test.dart --update-goldens
String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}

// خط عربي بديل للعائلات اللي مش عندنا (Roboto / FlutterTest / Noto Sans
// Arabic). قبل كده كان `/tmp/fonts/NotoSansArabic.ttf` — مسار على جهاز
// المطوّر بس، ومش موجود على الـrunner، فـ`_fontsReady` كانت false في الـCI
// و**١٠٨ لقطة تصميم بتتخطى بصمت** (`skip: !_fontsReady`). السويت كانت
// بتقول ~159 متخطّي ومحدش واخد باله.
// دلوقتي من ملف في الريبو نفسه: Noto Naskh Arabic Regular (SIL OFL، ومستخدم
// أصلًا كخط شاشة المحادثة).
File get _fallbackArabic =>
    File('assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf');

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    _fallbackArabic.existsSync();

const List<String> _appFontWeights = <String>[
  'Regular',
  'Medium',
  'SemiBold',
  'Bold',
];

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }

  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (_fallbackArabic.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
  }
  await roboto.load();

  final appFont = FontLoader('Cairo');
  var has = false;
  for (final weight in _appFontWeights) {
    final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    has = true;
    appFont.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (has) await appFont.load();

  // الخط الافتراضي للاختبار: من غيره أي نص من غير عائلة صريحة بيطلع
  // مربعات، وده كان بيخلّي شاشة الحالات تبان مكسورة وهي مش مكسورة.
  final testFont = FontLoader('FlutterTest');
  if (_fallbackArabic.existsSync()) {
    testFont.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
    await testFont.load();
  }

  final noto = FontLoader('Noto Sans Arabic');
  if (_fallbackArabic.existsSync()) {
    noto.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
    await noto.load();
  }
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  String? avatar,
  required String preview,
  required int minutes,
  int unread = 0,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
          avatarUrl: avatar,
        ),
      ],
      lastMessageText: preview,
      lastMessageAt:
          DateTime(2026, 12, 20, 21, 40).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

FakeRepository _chatsRepo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          avatar: avatarWoman1,
          preview: 'تمام، نتقابل الساعة ٧',
          minutes: 2,
          unread: 2,
        ),
        ChatSummary(
          id: 'g1',
          type: ChatType.group,
          title: 'الشلة',
          myRole: ChatRole.owner,
          seq: 22,
          members: const <ChatMemberInfo>[
            ChatMemberInfo(
              userId: 'me',
              role: ChatRole.owner,
              username: 'abdullah',
              displayName: 'عبدالله',
              avatarUrl: avatarMan1,
            ),
            ChatMemberInfo(
              userId: 'omar',
              role: ChatRole.member,
              username: 'omar',
              displayName: 'عمر',
              avatarUrl: avatarMan3,
            ),
          ],
          lastMessageText: 'عمر: أنا جاي بعد شوية',
          lastMessageAt: DateTime(2026, 12, 20, 21, 31),
          lastSenderId: 'omar',
        ),
        _direct(
          id: 'c2',
          uid: 'mona',
          name: 'منى',
          avatar: avatarWoman2,
          preview: 'ابعتلي الملف لما تخلص',
          minutes: 40,
        ),
        _direct(
          id: 'c3',
          uid: 'khaled',
          name: 'خالد',
          preview: 'أبشر',
          minutes: 120,
        ),
      ],
    );

ChatSummary _chatSummary() => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 6,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
          avatarUrl: avatarWoman1,
        ),
      ],
      lastMessageText: 'تمام، نتقابل بكره',
      lastMessageAt: DateTime(2026, 12, 20, 10, 32),
    );

FakeRepository _chatRepo() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(String id, int seq, String text,
          {String sender = 'friend', int minutes = 0, String? replyTo}) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        replyTo: replyTo,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chatSummary()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
        msg('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            sender: 'me', minutes: 2),
        msg('m3', 3, 'جامد والله، ألف مبروك', minutes: 4),
        msg('m4', 4, 'ربنا يكرمك. هتيجي القعدة بكره؟', sender: 'me', minutes: 6),
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة ٧', minutes: 7),
        msg('m6', 6, 'تمام، نتقابل بكره', sender: 'me', minutes: 8),
        // رسالتين باقتباس — واحدة واردة وواحدة صادرة. بلوك الاقتباس ليه
        // خلفية جوه الفقاعة، وكانت في الوارد تقريبًا نفس لون الفقاعة
        // (تباين 1.05:1) فمكانش بيبان كسطح خالص.
        msg('m7', 7, 'دي رسالة واردة باقتباس، عشان بلوك الاقتباس يبان',
            minutes: 9, replyTo: 'm6'),
        msg('m8', 8, 'وردي أنا كمان باقتباس على نفس الرسالة',
            sender: 'me', minutes: 10, replyTo: 'm5'),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime(2020, 1, 2, 21, 42);
  repo.readCeiling = 6;
  return repo;
}

Widget _app({required bool dark, required Widget home}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: dark ? AppTheme.dark() : AppTheme.light(),
    // التطبيق بيورّث Cairo لكل نص من غير عائلة صريحة (عن طريق الثيم)،
    // واللقطة لازم تحاكي ده؛ من غيره النص بيطلع مربعات في الاختبار.
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: home,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadAppFonts);
  setUp(mockRecordChannel);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  final screens = <String, Widget Function()>{
    'dp_chats': () => ChatListScreen(
          repository: _chatsRepo(),
          auth: AuthService(),
          me: _me,
          // الشريط محتاج ريبو حقيقي؛ من غير كده بيسقط على Supabase ويفشل
          // في الاختبار، فكان بيطلع «تعذّر تحميل الحالات» في اللقطة.
          statusRepository: FakeStatusRepository(feed: _feed()),
        ),
    'dp_chat': () => ChatScreen(
          repository: _chatRepo(),
          me: _me,
          chat: _chatSummary(),
        ),
    'dp_settings': () => SettingsScreen(
          repository: FakeRepository(me: _me),
          auth: AuthService(),
          me: _me,
        ),
    'dp_profile': () => ProfileScreen(
          repository: FakeRepository(me: _me)..avatars['me'] = avatarMan1,
          auth: AuthService(),
          me: _me,
        ),
    'dp_account': () => AccountSettingsScreen(
          repository: FakeRepository(me: _me)..abouts['me'] = _longBio,
          auth: AuthService(),
          me: _me,
          initialName: 'عبدالله',
        ),
    'dp_help': () => HelpScreen(
          service: PermissionService(gateway: _NoPlatformGateway()),
        ),
    'dp_group': () => GroupInfoScreen(
          repository: _chatsRepo(),
          chat: _groupChat(),
          me: _me,
        ),
    // بديل لقطات الشريط اللي اتشالت: نفس التلات أوضاع (عادي/فاضي/خطأ)
    // على المدخل الحقيقي — `StatusPage` في تاب «التحديثات».
    // **جوه الهيكل الكامل، مش جسم شاشة:** تاب «التحديثات» جزء من شاشة
    // المحادثات (شريط تنقّل سفلي + التاب المختار)، ولقطة لجسم `StatusPage`
    // لوحده مش بتمثّل اللي المستخدم بيشوفه ومش هتمسك عيب في الشريط أو في
    // مكان التاب. فبنبني `ChatListScreen` (نفس هيكل `dp_chats`) وبنضغط
    // «التحديثات» قبل الالتقاط — من غير أي تغيير في `lib/`.
    'dp_status_page': () => ChatListScreen(
          repository: FakeRepository(chats: <ChatSummary>[directChat()], me: _me),
          auth: AuthService(),
          me: _me,
          statusRepository: FakeStatusRepository(feed: _feed()),
        ),
    'dp_status_page_empty': () => ChatListScreen(
          repository: FakeRepository(chats: <ChatSummary>[directChat()], me: _me),
          auth: AuthService(),
          me: _me,
          statusRepository: FakeStatusRepository(),
        ),
    'dp_status_page_error': () => ChatListScreen(
          repository: FakeRepository(chats: <ChatSummary>[directChat()], me: _me),
          auth: AuthService(),
          me: _me,
          statusRepository: FakeStatusRepository()..loadError = StateError('offline'),
        ),
    // **متشال بقصد (٢٠٢٦-٠١-٠١):** `dp_status` · `dp_status_empty` ·
    // `dp_status_error` كانوا بيصوّروا `StatusTray`، والمكوّن ده **مش
    // مركّب في التطبيق** (قرار `qa_list_nav_test` N4: `trayCount = 0` في
    // `chat_list_screen.dart`). لقطة بتولّد مكوّن مش موجود في التطبيق
    // بتحمي تصميم مش شغّال، وبتوهم إن الشاشة دي متغطية.
    // **فراغ معروف:** المدخل الحقيقي للحالات هو `StatusPage` (تاب
    // «التحديثات») وهو **مش في خريطة اللقطات** — يعني الحالات مبقاش ليها
    // تغطية بصرية بعد الشيل. مسجّل، مش مخفي.
    'dp_permissions': () => PermissionsScreen(
          service: PermissionService(gateway: _NoPlatformGateway()),
        ),
    'dp_signin': () => SignInScreen(auth: AuthService()),
    // شيت البحث بيتفتح في bottom sheet بارتفاع محدود؛ في اللقطة بنحاكي
    // ده بغلاف بارتفاع ثابت بدل ما يترسم على الشاشة كلها.
    'dp_search': () => Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: 560,
              child: SearchMessagesSheet(
                repository: _chatRepo(),
                chatId: 'chat-1',
              ),
            ),
          ),
        ),
    'dp_firstrun': () => ProfileSetupScreen(
          repository: FakeRepository(me: _me),
          authUser: User(
            id: 'me',
            appMetadata: const <String, dynamic>{},
            userMetadata: const <String, dynamic>{},
            aud: 'authenticated',
            createdAt: '2026-12-01T00:00:00Z',
          ),
          onCreated: () {},
        ),
    'dp_starred': () => StarredScreen(repository: _chatsRepo()),
    'dp_stickers': () => Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: 360,
              child: StickerPickerSheet(store: StickerStore()),
            ),
          ),
        ),
    'dp_callhistory': () => CallHistoryScreen(repository: _CallFake()),
    'dp_chats_empty': () => ChatListScreen(
          repository: FakeRepository(me: _me),
          auth: AuthService(),
          me: _me,
          statusRepository: FakeStatusRepository(),
        ),
  };

  const sizes = <String, Size>{
    '320': Size(320, 640),
    // 360dp: أكتر مقاس شائع على أندرويد، وجهاز عبدالله (Infinix HOT 60
    // Pro) غالبًا عليه. 320 أصغر منه بكتير فالتخطيط الفعلي مش بيتقاس.
    '360': Size(360, 800),
    '412': Size(412, 915),
    '820': Size(820, 1180),
  };

  /// بيختار تاب «التحديثات» في شريط التنقّل السفلي قبل الالتقاط — اللقطة
  /// لازم تكون للشاشة اللي المستخدم بيشوفها، مش لجسم الصفحة لوحده.
  Future<void> openUpdatesTab(WidgetTester tester) async {
    await tester.tap(find.text('التحديثات').first);
    await tester.pumpAndSettle();
  }

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
    required Size size,
    required Widget Function() build,
    Future<void> Function(WidgetTester)? after,
    double scale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    // تكبير النص بييجي من المنصة نفسها مش من MediaQuery مصطنع: ده بيسيب
    // باقي إعدادات العرض على حالها.
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app(dark: dark, home: build()));
    await tester.pumpAndSettle();
    // خطوة تفاعل اختيارية قبل الالتقاط (زي اختيار تاب في شريط التنقّل).
    if (after != null) {
      await after(tester);
      await tester.pumpAndSettle();
    }
    // **الشغل الـasync الحقيقي مش بيخلص جوه `pump`**: الاختبار شغال في
    // FakeAsync، وقراءة `AssetManifest` (حزمة الملصقات المدمجة
    // `BuiltinStickers.available()`، سطر 390 في sticker_picker_sheet)
    // محتاجة زمن حقيقي. من غير السطر ده، `dp_stickers` كانت بتلتقط قبل ما
    // الحزمة توصل → بانل فاضي (اتشافت في التوليد 53176939824).
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    // شاشة المساعدة بتعمل مهلة 5 ثواني على قراءة الأذونات، وبتفضل معلّقة
    // في الاختبار (مفيش منصة بترد) — بنستناها تخلص بدل ما الاختبار يقع.
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  for (final entry in screens.entries) {
    for (final size in sizes.entries) {
      // 820 مش محتاج نسخة داكنة لكل شاشة: نهاري كفاية للمقارنة.
      testWidgets('${entry.key} ${size.key}', skip: !_fontsReady,
          (tester) async {
        await shoot(
          tester,
          '${entry.key}_${size.key}',
          dark: false,
          size: size.value,
          build: entry.value,
          after: entry.key.startsWith('dp_status_page')
              ? openUpdatesTab
              : null,
        );
      });
    }
    testWidgets('${entry.key} 412 dark', skip: !_fontsReady, (tester) async {
      await shoot(
        tester,
        '${entry.key}_412_dark',
        dark: true,
        size: const Size(412, 915),
        build: entry.value,
          after: entry.key.startsWith('dp_status_page')
              ? openUpdatesTab
              : null,
      );
    });
    testWidgets('${entry.key} 412 scale13', skip: !_fontsReady, (tester) async {
      await shoot(
        tester,
        '${entry.key}_412_scale13',
        dark: false,
        size: const Size(412, 915),
        build: entry.value,
          after: entry.key.startsWith('dp_status_page')
              ? openUpdatesTab
              : null,
        scale: 1.3,
      );
    });
    testWidgets('${entry.key} 320 scale13', skip: !_fontsReady, (tester) async {
      await shoot(
        tester,
        '${entry.key}_320_scale13',
        dark: false,
        size: const Size(320, 640),
        build: entry.value,
          after: entry.key.startsWith('dp_status_page')
              ? openUpdatesTab
              : null,
        scale: 1.3,
      );
    });
  }
}

ChatSummary _groupChat() => ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.owner,
      seq: 22,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: 'omar',
          role: ChatRole.member,
          username: 'omar',
          displayName: 'عمر',
          avatarUrl: avatarMan3,
        ),
        ChatMemberInfo(
          userId: 'sara',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
          avatarUrl: avatarWoman1,
        ),
      ],
      photoUrl: 'chat/g1/uid/group.png',
      lastMessageText: 'عمر: أنا جاي بعد شوية',
      lastMessageAt: DateTime(2026, 12, 20, 21, 31),
      lastSenderId: 'omar',
    );

StatusFeed _feed() {
  final now = DateTime(2026, 12, 20, 21);
  StatusAuthor author(String id, String name, String? avatar) =>
      StatusAuthor(id: id, displayName: name, avatarUrl: avatar);
  return StatusFeed(
    items: <StatusItem>[
      StatusItem(
        id: 's1',
        userId: 'sara',
        kind: 'text',
        text: 'يوم طويل، بس خلص',
        createdAt: now.subtract(const Duration(hours: 1)),
        expiresAt: now.add(const Duration(hours: 23)),
      ),
      StatusItem(
        id: 's2',
        userId: 'omar',
        kind: 'text',
        text: 'ماتش النهاردة كان جامد',
        createdAt: now.subtract(const Duration(hours: 3)),
        expiresAt: now.add(const Duration(hours: 21)),
      ),
    ],
    authors: <String, StatusAuthor>{
      'sara': author('sara', 'سارة', avatarWoman1),
      'omar': author('omar', 'عمر', avatarMan3),
    },
    mySeenIds: const <String>{},
  );
}

/// منصة مش موجودة (زي الاختبار): الحالة بترجع فورًا بدل ما تسيب مؤقت
/// معلّق، فالشاشة بتترسم وهي بتقول «مش متاح على الجهاز ده».
class _CallFake extends CallRepository {
  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async {
    if (offset > 0) return <CallSession>[];
    final now = DateTime(2026, 12, 20, 20);
    return <CallSession>[
      CallSession(
        id: '1',
        chatId: 'chat-1',
        callerId: 'friend',
        calleeId: 'me',
        status: CallStatus.missed,
        startedAt: now.subtract(const Duration(minutes: 5)),
        endedAt: now.subtract(const Duration(minutes: 4)),
      ),
      CallSession(
        id: '2',
        chatId: 'chat-1',
        callerId: 'me',
        calleeId: 'friend',
        status: CallStatus.ended,
        startedAt: now.subtract(const Duration(hours: 2)),
        endedAt: now.subtract(const Duration(hours: 2)),
        durationSeconds: 83,
      ),
    ];
  }

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'friend': 'سارة'};
}

class _NoPlatformGateway implements PermissionGateway {
  const _NoPlatformGateway();

  @override
  Future<PermissionState> status(AppPermission permission) async =>
      throw UnsupportedError('no platform channel');

  @override
  Future<PermissionState> request(AppPermission permission) async =>
      throw UnsupportedError('no platform channel');

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openNotificationSettings() async {}

  @override
  Future<bool> openAutostartSettings() async => false;

  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => false;

  @override
  Future<void> requestIgnoreBatteryOptimizations() async {}
}

const String _longBio =
    'مهندس برمجيات من القاهرة، بحب الشغل على تطبيقات الموبايل والأنظمة '
    'اللي بتشتغل أوفلاين. بقرا كتير في الأمن السيبراني، وبجري كل جمعة، '
    'وبحب القهوة السادة والكلام الطويل مع الأصحاب.';
