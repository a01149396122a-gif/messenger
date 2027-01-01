// زرار «مشاركة» على الويب: المهلة مش نجاح.
//
// على ديسكتوب كروم `navigator.share` موجود بس الشيت مش بيفتح والوعد ما
// بيتردّش. الكود كان بيستنى ٩٠ ثانية وبعدين يرجّع true، فالواجهة تفكر
// المشاركة نجحت وما تعملش حاجة: زرار ميّت بلا أي رد للمستخدم.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/share_service.dart';

void main() {
  test('وعد ما اتحلّش (مهلة) = مش نجاح', () {
    expect(webShareSucceeded(settled: false, aborted: false), isFalse,
        reason: 'المهلة كانت بترجّع true فالزرار يبقى ميّت');
  });

  test('قفل الشيت من المستخدم (AbortError) = متعامل معاه', () {
    expect(webShareSucceeded(settled: false, aborted: true), isTrue,
        reason: 'المستخدم قفل الشيت بنفسه — مفيش داعي لنسخ وتوست');
  });

  test('الوعد اتحلّ = نجاح', () {
    expect(webShareSucceeded(settled: true, aborted: false), isTrue);
  });

  test('النسخ الاحتياطي: مشاركة نص بترجع false معناها مش متاحة', () async {
    final ShareService service = ShareService(
      share: ({required String? url, required String? filePath, required String fileName, String? text}) async => false,
      shareTextHandler: (String _) async => false,
    );
    expect(await service.shareText('نص'), ShareOutcome.unsupported,
        reason: 'الفولباك (نسخ + توست) بيتفعّل لما المشاركة ترجّع false');
    final ShareService ok = ShareService(
      share: ({required String? url, required String? filePath, required String fileName, String? text}) async => true,
      shareTextHandler: (String _) async => true,
    );
    expect(await ok.shareText('نص'), ShareOutcome.shared);
  });
}
