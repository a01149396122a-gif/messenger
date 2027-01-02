import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_repository.dart';

/// «حذف مدخل من سجل المكالمات» بيخفي الصف **عند صاحبه بس**: الصف واحد
/// للطرفين، فالحذف المباشر كان هيمسحه عند الاتنين.
void main() {
  Map<String, dynamic> row({
    String caller = 'a',
    String callee = 'b',
    bool hiddenCaller = false,
    bool hiddenCallee = false,
  }) =>
      <String, dynamic>{
        'caller_id': caller,
        'callee_id': callee,
        'hidden_for_caller': hiddenCaller,
        'hidden_for_callee': hiddenCallee,
      };

  test('المتصل أخفى: مخفي عنده ولسه ظاهر عند المستقبل', () {
    final r = row(hiddenCaller: true);
    expect(callHiddenForMe(r, 'a'), isTrue);
    expect(callHiddenForMe(r, 'b'), isFalse);
  });

  test('المستقبل أخفى: العكس', () {
    final r = row(hiddenCallee: true);
    expect(callHiddenForMe(r, 'b'), isTrue);
    expect(callHiddenForMe(r, 'a'), isFalse);
  });

  test('من غير إخفاء: ظاهر للاتنين', () {
    final r = row();
    expect(callHiddenForMe(r, 'a'), isFalse);
    expect(callHiddenForMe(r, 'b'), isFalse);
  });

  test('مش طرف في المكالمة: مش مخفي عندي', () {
    expect(callHiddenForMe(row(hiddenCaller: true, hiddenCallee: true), 'c'),
        isFalse);
  });
}
