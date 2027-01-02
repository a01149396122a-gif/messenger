// test-quality: بيانات: تخزين القوائم المخصصة (chat.custom_lists.v1) — التست بيقرا المفتاح مش بيلمس واجهة
// سبب الملف: الفحص شاف «إضافة إلى القائمة ← قائمة جديدة» وطلع منه من غير
// أي أثر — لا توست ولا مفتاح في التخزين. القوائم **محلية على الجهاز** عن
// قصد (مفيش جدول في الـschema)، فالدليل الوحيد على إنها بتشتغل هو مفتاح
// `chat.custom_lists.v1` في التخزين. التست ده بيثبت إن الإنشاء من قايمة
// المحادثة بيكتب فعلًا، وإن القايمة بترجع بعد إعادة التحميل.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_custom_lists.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ChatCustomListsStore.instance.resetForTest();
  });

  test('«قائمة جديدة» من قايمة المحادثة بتتحفظ في التخزين', () async {
    final ChatCustomList? created =
        await ChatCustomListsStore.instance.createWithChat('العيلة', 'chat-1');

    expect(created, isNotNull);
    expect(created!.name, 'العيلة');
    expect(created.chatIds, <String>['chat-1']);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(ChatCustomListsStore.storageKey);
    expect(raw, isNotNull, reason: 'القايمة مش مكتوبة في التخزين');
    expect(raw, contains('العيلة'));
    expect(raw, contains('chat-1'));
  });

  test('القايمة بترجع بعد إعادة التحميل من التخزين', () async {
    await ChatCustomListsStore.instance.createWithChat('شغل', 'chat-2');
    await ChatCustomListsStore.instance.resetForTest();
    // resetForTest بيمسح التخزين، فبنكتب القايمة تاني عشان نقيس التحميل.
    await ChatCustomListsStore.instance.createWithChat('شغل', 'chat-2');
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(ChatCustomListsStore.storageKey);
    expect(raw, isNotNull);

    // محاكاة إقلاع جديد: نفس التخزين، حالة فاضية في الذاكرة.
    await ChatCustomListsStore.instance.resetForTest();
    await prefs.setString(ChatCustomListsStore.storageKey, raw!);
    await ChatCustomListsStore.instance.load();

    expect(ChatCustomListsStore.instance.lists.value.length, 1);
    expect(ChatCustomListsStore.instance.lists.value.first.name, 'شغل');
  });

  test('اسم فاضي = مفيش قايمة (مفيش صف وهمي)', () async {
    final ChatCustomList? created = await ChatCustomListsStore.instance
        .createWithChat('   ', 'chat-3');
    expect(created, isNull);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(ChatCustomListsStore.storageKey), isNull);
  });
}
