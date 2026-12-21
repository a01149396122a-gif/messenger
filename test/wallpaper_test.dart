import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/chat_wallpaper_store.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/data/models/chat_wallpaper.dart';
import 'package:messenger/features/chat/chat_wallpaper_layer.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

void main() {
  group('ChatWallpaper', () {
    test('اللون الواحد بيروح ويرجع زي ما هو', () {
      const wallpaper = ChatWallpaper(
        kind: WallpaperKind.solid,
        colorA: '#101820',
        dim: 0.3,
      );
      final json = wallpaper.toJson()!;
      expect(json['kind'], 'solid');
      expect(json['colorA'], '#101820');
      final back = ChatWallpaper.fromJson(json);
      expect(back.kind, WallpaperKind.solid);
      expect(back.colorA, '#101820');
      expect(back.dim, closeTo(0.3, 0.001));
    });

    test('الافتراضي مش بيتخزن أصلاً', () {
      expect(const ChatWallpaper.inherit().toJson(), isNull);
      expect(ChatWallpaper.fromJson(null).kind, WallpaperKind.inherit);
      expect(ChatWallpaper.tryParse(null), isNull);
      expect(ChatWallpaper.tryParse(''), isNull);
      expect(ChatWallpaper.tryParse('مش جيسون'), isNull);
    });

    test('نوع مش معروف بيرجع للافتراضي بدل ما يقع', () {
      final parsed = ChatWallpaper.tryParse('{"kind":"video","dim":0.2}')!;
      expect(parsed.kind, WallpaperKind.inherit);
    });

    test('التعتيم بيتحدد بين 0 و 0.85', () {
      expect(ChatWallpaper.fromJson({'kind': 'solid', 'dim': 5}).dim, 0.85);
      expect(ChatWallpaper.fromJson({'kind': 'solid', 'dim': -3}).dim, 0);
    });

    test('الصورة المحلية بتحفظ البصمة بس', () {
      const wallpaper = ChatWallpaper(
        kind: WallpaperKind.customLocal,
        sha256: 'abc123',
      );
      final json = wallpaper.toJson()!;
      expect(json['sha256'], 'abc123');
      expect(json.containsKey('url'), isFalse);
      expect(ChatWallpaper.fromJson(json).sha256, 'abc123');
    });
  });

  group('ChatWallpaperStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      LocalMessageStore.currentUser = 'user-a';
      ChatWallpaperStore.resetScope();
    });

    tearDown(() {
      LocalMessageStore.currentUser = null;
      ChatWallpaperStore.resetScope();
    });

    test('بيحفظ ويقرأ الخلفية للمستخدم الحالي', () async {
      final store = ChatWallpaperStore();
      await store.set(
        'chat-1',
        const ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#0B0E11', colorB: '#072229'),
      );
      final loaded = await store.get('chat-1');
      expect(loaded.kind, WallpaperKind.gradient);
      expect(loaded.colorB, '#072229');
    });

    test('الاختيار بيتخزن تحت المستخدم، مش مشترك بين الحسابات', () async {
      final store = ChatWallpaperStore();
      await store.set(
        'chat-1',
        const ChatWallpaper(kind: WallpaperKind.solid, colorA: '#101820'),
      );
      LocalMessageStore.currentUser = 'user-b';
      final other = await store.get('chat-1');
      expect(other.kind, WallpaperKind.inherit);
    });

    test('الرجوع للافتراضي بيمسح المفتاح', () async {
      final store = ChatWallpaperStore();
      await store.set(
        'chat-1',
        const ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#0B0E11'),
      );
      await store.set('chat-1', const ChatWallpaper.inherit());
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((key) => key.startsWith('wallpaper_v1_')),
        isEmpty,
      );
    });

    test('مزامنة السيرفر مابتكتبش فوق اختيار محلي موجود', () async {
      final store = ChatWallpaperStore();
      await store.set(
        'chat-1',
        const ChatWallpaper(kind: WallpaperKind.solid, colorA: '#101820'),
      );
      await store.syncFromServer(<String, ChatWallpaper>{
        'chat-1': const ChatWallpaper(kind: WallpaperKind.solid, colorA: '#1A1410'),
        'chat-2': const ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#101820'),
      });
      expect((await store.get('chat-1')).colorA, '#101820');
      expect((await store.get('chat-2')).kind, WallpaperKind.doodle);
    });
  });

  group('ChatWallpaperLayer', () {
    Future<void> pumpKind(WidgetTester tester, ChatWallpaper wallpaper) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 300,
              height: 400,
              child: ChatWallpaperLayer(wallpaper: wallpaper),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('كل نوع بيرسم من غير أخطاء', (tester) async {
      for (final wallpaper in <ChatWallpaper>[
        const ChatWallpaper.inherit(),
        const ChatWallpaper(kind: WallpaperKind.solid, colorA: '#101820'),
        const ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#0B0E11', colorB: '#072229'),
        const ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#0B0E11'),
        const ChatWallpaper(kind: WallpaperKind.customLocal, sha256: 'missing'),
      ]) {
        await pumpKind(tester, wallpaper);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('لون غلط بيرجع للافتراضي بدل ما يقع', (tester) async {
      await pumpKind(
        tester,
        const ChatWallpaper(kind: WallpaperKind.solid, colorA: 'zzz'),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(ColoredBox), findsWidgets);
      final box = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byType(ChatWallpaperLayer),
          matching: find.byType(ColoredBox),
        ).first,
      );
      // اللون الغلط بيرجع لخلفية الشات من باليت الشات النهاري (مش توكنز
      // الوضع الغامق، اللي كانت بتطلع خلفية سودا في الوضع الفاتح).
      expect(box.color, AppChatColors.light.chatBackground);
    });
  });
}
