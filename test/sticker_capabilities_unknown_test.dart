// عطل: فشل التحقق من قدرات الملصقات كان بيرجّع «مفيش إمكانيات»، فالواجهة
// بتخفي أزرار «ضيف لحزمة» و«عدّل» — المستخدم يفتكر الميزة اتشالت.
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/sticker_store.dart';

void main() {
  test('من غير عميل: «مش عارفين» مش «مفيش إمكانيات»', () async {
    final caps = await StickerStore(client: null).stickerCapabilities();
    expect(caps.known, isFalse);
  });

  test('«مش عارفين» ليها كائن جاهز ومميّز', () {
    expect(StickerCapabilities.unknown.known, isFalse);
    expect(StickerCapabilities.none.known, isTrue);
    expect(StickerCapabilities.none.addToPack, isFalse);
  });

  test('الأزرار بتفضل ظاهرة لما القدرات مش معروفة', () {
    final caps = StickerCapabilities.unknown;
    final onServer = true;
    expect(onServer && (caps.addToPack || !caps.known), isTrue);
    expect(onServer && (caps.editSticker || !caps.known), isTrue);
  });

  test('«مفيش إمكانيات» (رفض حقيقي) بتخفي الأزرار زي الأول', () {
    const caps = StickerCapabilities.none;
    final onServer = true;
    expect(onServer && (caps.addToPack || !caps.known), isFalse);
    expect(onServer && (caps.editSticker || !caps.known), isFalse);
  });
}
