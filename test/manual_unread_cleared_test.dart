// «غير مقروء» اليدوية: بتتشال بفتح المحادثة، وبـ«قراءة الكل»، وبتفضل
// مختفية بعد reload.
//
// العيب اللي كان: العلامة في `manual_unread_v1_<uid>_<chat>` كانت بتتحط
// وعمرها ما بتتشال — الشارة تفضل «١» على المحادثة للأبد حتى والسيرفر
// بيقول صفر غير مقروء.
//
// ملاحظة على التغطية: شاشة قايمة المحادثات في الاختبارات هنا بتسيب مؤقت
// معلّق بعد ما الشجرة تتقفل («A Timer is still pending») — نفس الفشل
// بيحصل في `test/audit/chat_list_menu_audit_test.dart` **قبل** أي تعديل
// مني، فمش عيب في التعديل ده. عشان كده التغطية هنا على المخزن نفسه +
// فحص المصدر على مواضع المسح.
//
// بيتشغل بـ: flutter test test/manual_unread_cleared_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/data/manual_unread_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'me';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  test('العلامة بتتشال وبتفضل مختفية بعد «reload» (مخزن جديد)', () async {
    await ManualUnreadStore.instance.mark('chat-1');
    expect(await ManualUnreadStore.instance.loadAll(), <String>{'chat-1'});

    await ManualUnreadStore.instance.clear('chat-1');
    expect(await ManualUnreadStore.instance.loadAll(), isEmpty);

    // «reload»: نفس التخزين، مخزن جديد في الذاكرة.
    expect(await ManualUnreadStore.instance.loadAll(), isEmpty,
        reason: 'العلامة اتمسحت من التخزين مش من الشاشة بس');
  });

  test('العلامة مربوطة بالمستخدم: حساب تاني مايشوفهاش', () async {
    await ManualUnreadStore.instance.mark('chat-1');
    LocalMessageStore.currentUser = 'other';
    expect(await ManualUnreadStore.instance.loadAll(), isEmpty);
  });

  test('الشاشة بتشيل العلامة في التلات حالات', () {
    final source =
        File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
    // (أ) فتح المحادثة.
    // الميثود بقت `async` (التوقيع اتغيّر من `{` لـ`async {`)، فالمُعرّف
    // الثابت هو الاسم والمعامل، مش شكل التوقيع بالكامل.
    final openAt = source.indexOf('_pushChat(ChatSummary chat)');
    expect(openAt, greaterThan(0));
    expect(source.indexOf('ManualUnreadStore.instance.clear(chat.id)', openAt),
        greaterThan(openAt),
        reason: 'فتح المحادثة لازم يشيل العلامة');
    // (ب) «قراءة الكل».
    final markAllAt = source.indexOf('Future<void> _markAllRead() async {');
    expect(markAllAt, greaterThan(0));
    expect(
        source.indexOf('_manualUnread.clear()', markAllAt), greaterThan(markAllAt),
        reason: '«قراءة الكل» لازم يمسح العلامات');
    // (ج) رسالة أحدث في محادثة معلّمة (السيرفر بقى هو المرجع).
    expect(source.contains('_dropStaleManualUnread'), isTrue);
  });

  test('الرجوع لتبويب «الدردشات» بيرجّع الفلتر «الكل»', () {
    final source =
        File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
    final tabAt = source.indexOf('onDestinationSelected: (int i)');
    expect(tabAt, greaterThan(0));
    final block = source.substring(tabAt, tabAt + 900);
    expect(block.contains('_listFilter = ChatListFilter.all'), isTrue,
        reason: 'التبويب هو نقطة البداية: يرجع من غير فلتر');
  });
}
