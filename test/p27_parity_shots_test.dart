@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_repository.dart';
import 'package:messenger/features/chat/chat_info_screen.dart';
import 'package:messenger/features/chat/chat_media_bubble.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// لقطات تحقق p27: ٣٦٠×٦٤٠ لكل شاشة من النقط الثمانية.
///
/// flutter test test/p27_parity_shots_test.dart --update-goldens
///
/// المخرجات في test/shots/p27/.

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

Future<void> _loadFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final FontLoader icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final FontLoader cairo = FontLoader(AppFonts.family);
  for (final String n in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final File f = File('assets/fonts/cairo/Cairo-$n.ttf');
    if (!f.existsSync()) continue;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)),
    );
  }
  await cairo.load();
  // خط الإيموجي: بيئة `flutter test` مافهاش أي خط إيموجي، فالإيموجي كانت
  // بتترسم مربعات فاضية في اللقطات (مش في المتصفح). لو الملف موجود
  // (EMOJI_FONT أو /tmp/e2.ttf) بنحمّله، وإلا اللقطة بتكمل من غيره.
  final String? emojiPath = Platform.environment['EMOJI_FONT'] ??
      (File('/tmp/e2.ttf').existsSync() ? '/tmp/e2.ttf' : null);
  if (emojiPath != null) {
    final File ef = File(emojiPath);
    if (ef.existsSync()) {
      final FontLoader emoji = FontLoader('Noto Color Emoji');
      emoji.addFont(
        Future<ByteData>.value(ByteData.view(ef.readAsBytesSync().buffer)),
      );
      await emoji.load();
    }
  }
  final File naskh = File('assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf');
  if (naskh.existsSync()) {
    final FontLoader n = FontLoader(AppFonts.chatFamily);
    n.addFont(
      Future<ByteData>.value(ByteData.view(naskh.readAsBytesSync().buffer)),
    );
    await n.load();
  }
}

ChatSummary _direct() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 12,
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

ChatSummary _group() => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 14,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'owner',
          role: ChatRole.owner,
          username: 'sara',
          displayName: 'سارة',
        ),
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.admin,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        const ChatMemberInfo(
          userId: 'u3',
          role: ChatRole.member,
          username: 'omar',
          displayName: 'عمر',
        ),
      ],
    );

FakeRepository _chatRepo({bool group = false}) {
  final DateTime at = DateTime(2026, 12, 24, 11, 0);
  ChatMessage msg(
    String id,
    int seq,
    String text, {
    String? sender,
    String type = 'text',
    int minutes = 0,
    Map<String, dynamic>? meta,
    String? replyTo,
    DateTime? editedAt,
  }) =>
      ChatMessage(
        id: id,
        chatId: group ? 'group-1' : 'chat-1',
        seq: seq,
        senderId: sender ?? (group ? 'owner' : 'friend'),
        content: text,
        type: type,
        metadata: meta,
        replyTo: replyTo,
        editedAt: editedAt,
        createdAt: at.add(Duration(minutes: minutes)),
      );

  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[group ? _group() : _direct()],
    messages: <String, List<ChatMessage>>{
      (group ? 'group-1' : 'chat-1'): <ChatMessage>[
        msg('m1', 1, 'شوف الصورة دي من المشتل', sender: 'me', minutes: 0),
        msg('m2', 2, 'وصلت، تمام', minutes: 1),
        msg(
          'm3',
          3,
          'تمام، هبعتلك التقرير',
          sender: 'me',
          minutes: 2,
          replyTo: 'm2',
          editedAt: at.add(const Duration(minutes: 3)),
        ),
      ],
    },
  );
  // تفاعل على رسالة واردة وتفاعل على رسالة صادرة.
  repo.reactions['m2'] = const ReactionSummary(
    counts: <String, int>{'❤️': 2},
    mine: null,
    reactors: <String, List<String>>{
      '❤️': <String>['me', 'friend'],
    },
  );
  repo.reactions['m3'] = const ReactionSummary(
    counts: <String, int>{'👍': 1},
    mine: '👍',
    reactors: <String, List<String>>{
      '👍': <String>['friend'],
    },
  );
  return repo;
}

ThemeData _dark() => AppTheme.build(
      brightness: Brightness.dark,
      palette: AppPalette.waDark,
    );

Widget _wrap(Widget home, ThemeData theme) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaCache.debugResolver = (String path, String? bucket) async {
      final File f = path.endsWith('.m4a')
          ? File('test/fixtures/v.m4a')
          : File('test/fixtures/pink.png');
      return f.existsSync() ? f : null;
    };
  });
  tearDown(() => MediaCache.debugResolver = null);

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('chat reactions + edited', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _chatRepo();
    await tester.pumpWidget(
      _wrap(
        ChatScreen(repository: repo, me: repo.me, chat: _direct()),
        _dark(),
      ),
    );
    await settle(tester);
    await tester.runAsync(() async {
      await precacheImage(
        FileImage(File('test/fixtures/pink.png')),
        tester.element(find.byType(MaterialApp)),
      );
    });
    await tester.pump(const Duration(milliseconds: 120));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/chat_reactions.png'),
    );
  });

  testWidgets('reply bar', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _chatRepo();
    await tester.pumpWidget(
      _wrap(
        ChatScreen(repository: repo, me: repo.me, chat: _direct()),
        _dark(),
      ),
    );
    await settle(tester);
    await tester.longPress(find.text('شوف الصورة دي من المشتل').first);
    await tester.pump(const Duration(milliseconds: 300));
    final Finder reply = find.text('رد على الرسالة');
    if (reply.evaluate().isNotEmpty) {
      await tester.tap(reply.first);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/reply_bar.png'),
    );
  });

  testWidgets('media meta placement', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _mediaRepo();
    await tester.pumpWidget(
      _wrap(
        ChatScreen(repository: repo, me: repo.me, chat: _direct()),
        _dark(),
      ),
    );
    await settle(tester);
    await tester.runAsync(() async {
      await precacheImage(
        FileImage(File('test/fixtures/pink.png')),
        tester.element(find.byType(MaterialApp)),
      );
    });
    await tester.pump(const Duration(milliseconds: 120));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/chat_media.png'),
    );
  });

  testWidgets('album: صورتين في صف', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DateTime at = DateTime(2026, 12, 24, 11, 0);
    ChatMessage img(String id, int seq, int seconds) => ChatMessage(
          id: id,
          chatId: 'chat-1',
          seq: seq,
          senderId: 'friend',
          content: '',
          type: 'image',
          metadata: <String, dynamic>{
            'path': 'chat-1/pink.png',
            'width': 1200,
            'height': 900,
          },
          createdAt: at.add(Duration(seconds: seconds)),
        );
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          img('a1', 1, 0),
          img('a2', 2, 5),
        ],
      },
    );
    await tester.pumpWidget(
      _wrap(
        ChatScreen(repository: repo, me: repo.me, chat: _direct()),
        _dark(),
      ),
    );
    await settle(tester);
    await tester.runAsync(() async {
      await precacheImage(
        FileImage(File('test/fixtures/pink.png')),
        tester.element(find.byType(MaterialApp)),
      );
    });
    await tester.pump(const Duration(milliseconds: 120));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/album_row.png'),
    );
  });

  testWidgets('album: ٣ صور متتالية مش بتضيع', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DateTime at = DateTime(2026, 12, 24, 11, 0);
    ChatMessage img(String id, int seq, int seconds) => ChatMessage(
          id: id,
          chatId: 'chat-1',
          seq: seq,
          senderId: 'friend',
          content: '',
          type: 'image',
          metadata: <String, dynamic>{
            'path': 'chat-1/pink.png',
            'width': 1200,
            'height': 900,
          },
          createdAt: at.add(Duration(seconds: seconds)),
        );
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[img('b1', 1, 0), img('b2', 2, 5), img('b3', 3, 10)],
      },
    );
    await tester.pumpWidget(
      _wrap(ChatScreen(repository: repo, me: repo.me, chat: _direct()), _dark()),
    );
    await settle(tester);
    // ٣ صور = صف فيه صورتين + صف فيه صورة. لو التجميع غلط واحدة منهم
    // بتختفي (الصف بيبقى فاضي مرتين).
    expect(find.byType(ChatImageBubble), findsNWidgets(3));
  });

  testWidgets('اللاتيني في الفقاعة', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DateTime at = DateTime(2026, 12, 24, 11, 0);
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'l1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'friend',
            content: 'QA Test 2026 — Release v1.2',
            createdAt: at,
          ),
          ChatMessage(
            id: 'l2',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: 'تمام، Flutter Web Build 192',
            createdAt: at.add(const Duration(minutes: 1)),
          ),
        ],
      },
    );
    await tester.pumpWidget(
      _wrap(ChatScreen(repository: repo, me: repo.me, chat: _direct()), _dark()),
    );
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/latin_text.png'),
    );
  });

  testWidgets('image with caption', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DateTime at = DateTime(2026, 12, 24, 11, 0);
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[_direct()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'c1',
            chatId: 'chat-1',
            seq: 1,
            senderId: 'me',
            content: 'دي صورة من الرحلة',
            type: 'image',
            metadata: <String, dynamic>{'path': 'chat-1/pink.png'},
            createdAt: at,
          ),
        ],
      },
    );
    await tester.pumpWidget(
      _wrap(
        ChatScreen(repository: repo, me: repo.me, chat: _direct()),
        _dark(),
      ),
    );
    await settle(tester);
    await tester.runAsync(() async {
      await precacheImage(
        FileImage(File('test/fixtures/pink.png')),
        tester.element(find.byType(MaterialApp)),
      );
    });
    await tester.pump(const Duration(milliseconds: 120));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/image_caption.png'),
    );
  });

  testWidgets('group sender names', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _chatRepo(group: true);
    await tester.pumpWidget(
      _wrap(
        ChatScreen(repository: repo, me: repo.me, chat: _group()),
        _dark(),
      ),
    );
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/group_chat.png'),
    );
  });

  testWidgets('group info tabs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _chatRepo(group: true);
    await tester.pumpWidget(
      _wrap(
        GroupInfoScreen(repository: repo, chat: _group(), me: repo.me),
        _dark(),
      ),
    );
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/group_info.png'),
    );
  });

  testWidgets('person info', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final FakeRepository repo = _chatRepo();
    await tester.pumpWidget(
      _wrap(
        ChatInfoScreen(repository: repo, chat: _direct(), me: repo.me),
        _dark(),
      ),
    );
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/person_info.png'),
    );
  });

  testWidgets('call history', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DateTime base = DateTime(2026, 12, 24, 9, 0);
    final List<CallSession> calls = <CallSession>[
      CallSession(
        id: 'c1',
        chatId: 'chat-1',
        callerId: 'me',
        calleeId: 'friend',
        status: CallStatus.ended,
        startedAt: base,
        durationSeconds: 84,
      ),
      CallSession(
        id: 'c2',
        chatId: 'chat-1',
        callerId: 'friend',
        calleeId: 'me',
        status: CallStatus.missed,
        startedAt: base.subtract(const Duration(hours: 3)),
      ),
      CallSession(
        id: 'c3',
        chatId: 'chat-1',
        callerId: 'me',
        calleeId: 'friend',
        status: CallStatus.ended,
        startedAt: base.subtract(const Duration(days: 1)),
        durationSeconds: 12,
      ),
    ];
    await tester.pumpWidget(
      _wrap(
        CallHistoryScreen(repository: _FakeCalls(calls)),
        _dark(),
      ),
    );
    await settle(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/p27/calls.png'),
    );
  });
}

/// ميديا فقط: بيت الصوت + الصورة + الملف — لفحص مكان الوقت في كل نوع.
FakeRepository _mediaRepo() {
  final DateTime at = DateTime(2026, 12, 24, 11, 0);
  ChatMessage msg(
    String id,
    int seq,
    String type, {
    String? sender,
    int minutes = 0,
    Map<String, dynamic>? meta,
  }) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender ?? 'friend',
        content: '',
        type: type,
        metadata: meta,
        createdAt: at.add(Duration(minutes: minutes)),
      );
  return FakeRepository(
    chats: <ChatSummary>[_direct()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('v1', 1, 'voice',
            meta: <String, dynamic>{
              'path': 'chat-1/v1.m4a',
              'duration': 12,
              'waveform': <int>[6, 12, 8, 16, 10, 18, 7, 14, 9, 12, 6, 15],
            }),
        msg('i1', 2, 'image',
            sender: 'me',
            minutes: 1,
            meta: <String, dynamic>{'path': 'chat-1/pink.png'}),
        msg('f1', 3, 'file',
            minutes: 2,
            meta: <String, dynamic>{
              'path': 'chat-1/f1.pdf',
              'name': 'تقرير-المراجعة.pdf',
              'size': 2411520,
              'mime': 'application/pdf',
            }),
      ],
    },
  );
}

class _FakeCalls extends CallRepository {
  _FakeCalls(this.calls);

  final List<CallSession> calls;

  @override
  String? get myUid => 'me';

  @override
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async =>
      calls;

  @override
  Future<Map<String, String>> namesFor(Iterable<String> uids) async =>
      <String, String>{'friend': 'سارة'};
}

/// مستخدم الاختبار — بيستخدمه FakeRepository افتراضيًا.
const AppUser _unusedMe = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);
