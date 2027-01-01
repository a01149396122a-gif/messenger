import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_wallpaper_store.dart';
import 'package:messenger/data/draft_store.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/data/manual_unread_store.dart';
import 'package:messenger/data/message_sync_state.dart';
import 'package:messenger/domain/models/chat_wallpaper.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/data/sync_limits.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// المخازن المحلية المربوطة بالمستخدم: المفتاح بيتحسب **قبل** أول `await`.
///
/// لو المفتاح اتحسب بعده، تسجيل خروج (أو دخول حساب تاني) في نص الطلب
/// بيخلّي الكتابة (أو القراءة) تروح لحساب تاني على نفس الجهاز — مسودة حد
/// تظهر لحد، أو علامة «غير مقروء» تتحط على محادثة حساب تاني.
///
/// و`LocalMessageStore` نفسه: فشل التخزين معناه «مفيش كاش»، مش استثناء
/// في وش فتح الشات أو تسجيل الخروج.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = null;
    LocalMessageStore.debugPrefs = SharedPreferences.getInstance;
    DraftStore.debugPrefs = SharedPreferences.getInstance;
    ManualUnreadStore.debugPrefs = SharedPreferences.getInstance;
    ChatWallpaperStore.debugPrefs = SharedPreferences.getInstance;
    ChatWallpaperStore.resetScope();
  });

  /// بتخلي `getInstance` تغيّر المستخدم قبل ما ترد.
  void switchUserInsideAwait(void Function() switchTo) {
    Future<SharedPreferences> hook() async {
      final prefs = await SharedPreferences.getInstance();
      switchTo();
      return prefs;
    }

    DraftStore.debugPrefs = hook;
    ManualUnreadStore.debugPrefs = hook;
    ChatWallpaperStore.debugPrefs = hook;
  }

  group('المسودات (DraftStore)', () {
    test('تغيير المستخدم في نص الحفظ مش بيكتب مسودة حد', () async {
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      await DraftStore().save('chat-1', 'مسودة');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('draft_v1_a_chat-1'), isNull,
          reason: 'الطلب بدأ لحساب a: ما ينفعش يكتب بعد ما الحساب اتغير');
      expect(prefs.getString('draft_v1_b_chat-1'), isNull,
          reason: 'ولا يكتب مسودة حساب الطلب في مفتاح الحساب الجديد');
    });

    test('تغيير المستخدم في نص القراءة مش بيرجّع مسودة حساب تاني', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'draft_v1_b_chat-1': 'مسودة ب',
      });
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      expect(await DraftStore().load('chat-1'), '');
    });

    test('قايمة المسودات ما بتخلطش حسابين', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'draft_v1_b_chat-1': 'مسودة ب',
      });
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      expect(await DraftStore().loadAll(), isEmpty);
    });

    test('الحفظ العادي (من غير تغيير حساب) لسه شغال', () async {
      LocalMessageStore.currentUser = 'a';
      await DraftStore().save('chat-1', 'مسودة أ');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('draft_v1_a_chat-1'), 'مسودة أ');
      expect(await DraftStore().load('chat-1'), 'مسودة أ');
    });
  });

  group('علامة «غير مقروءة» (ManualUnreadStore)', () {
    test('تغيير المستخدم في نص التعليم مش بيلوّن محادثة حساب تاني', () async {
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      await ManualUnreadStore.instance.mark('chat-1');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('manual_unread_v1_a_chat-1'), isNull);
      expect(prefs.getBool('manual_unread_v1_b_chat-1'), isNull);
    });

    test('تغيير المستخدم في نص المسح مش بيمسح علامة حساب تاني', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'manual_unread_v1_b_chat-1': true,
      });
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      await ManualUnreadStore.instance.clear('chat-1');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('manual_unread_v1_b_chat-1'), isTrue);
    });

    test('التعليم العادي لسه شغال', () async {
      LocalMessageStore.currentUser = 'a';
      await ManualUnreadStore.instance.mark('chat-1');
      expect(await ManualUnreadStore.instance.loadAll(), {'chat-1'});
      await ManualUnreadStore.instance.clear('chat-1');
      expect(await ManualUnreadStore.instance.loadAll(), isEmpty);
    });
  });

  group('خلفيات المحادثات (ChatWallpaperStore)', () {
    const solid = ChatWallpaper(kind: WallpaperKind.solid, colorA: '#112233');

    test('تغيير المستخدم في نص الحفظ مش بيكتب خلفية حساب تاني', () async {
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      await ChatWallpaperStore().set('chat-1', solid);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('wallpaper_v1_a_chat-1'), isNull);
      expect(prefs.getString('wallpaper_v1_b_chat-1'), isNull);
    });

    test('تغيير المستخدم في نص القراءة مش بياخد خلفية حساب تاني', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'wallpaper_v1_b_chat-1': '{"kind":"solid","colorA":"#112233","dim":0.45}',
      });
      LocalMessageStore.currentUser = 'a';
      switchUserInsideAwait(() => LocalMessageStore.currentUser = 'b');

      final wallpaper = await ChatWallpaperStore().get('chat-1');
      expect(wallpaper.isInherit, isTrue,
          reason: 'خلفية b ما تظهرش لحساب a');
    });

    test('الحفظ والقراءة العاديين لسه شغالين', () async {
      LocalMessageStore.currentUser = 'a';
      await ChatWallpaperStore().set('chat-1', solid);
      final wallpaper = await ChatWallpaperStore().get('chat-1');
      expect(wallpaper.kind, WallpaperKind.solid);
      expect(wallpaper.colorA, '#112233');
    });
  });

  group('الكاش المحلي (LocalMessageStore)', () {
    test('فشل قراءة التخزين بيرجّع فاضي مش استثناء', () async {
      LocalMessageStore.currentUser = 'a';
      LocalMessageStore.debugPrefs = () async => throw StateError('no prefs');

      expect(await LocalMessageStore().load('chat-1'), isEmpty);
    });

    test('فشل التخزين في clear مش بيرمي (تسجيل الخروج بيكمّل)', () async {
      LocalMessageStore.currentUser = 'a';
      LocalMessageStore.debugPrefs = () async => throw StateError('no prefs');

      await expectLater(LocalMessageStore().clear('chat-1'), completes);
    });
  });

  group('سقف الرسايل', () {
    test('سعة المخزن الافتراضية هي نفس السقف الواحد', () {
      expect(MessageSyncState().capacity, kMaxHeldMessages);
    });
  });

  group('إشارات المحادثة (SupabaseChatRepository)', () {
    test('قفل الاشتراك بيشيل controllers الإشارات كلها', () async {
      final repository = SupabaseChatRepository(
        client: SupabaseClient('http://127.0.0.1:1', 'test-key'),
      );
      // الشاشة بتفتح الشات: بتسمع إشارات الاختفاء (وغيرها).
      repository.disappearingSignals('chat-1');
      repository.typingSignals('chat-1');
      repository.readReceiptSignals('chat-1');
      repository.deliveryReceiptSignals('chat-1');
      expect(repository.debugSignalControllerCount, 4);

      final subscription =
          repository.watchMessages('chat-1').listen((_) {}, onError: (_) {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await subscription.cancel();

      expect(repository.debugSignalControllerCount, 0,
          reason: 'مفيش controller بيفضل في الذاكرة بعد قفل المحادثة');
    });
  });
}
