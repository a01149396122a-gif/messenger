// الحذف للجميع / التعديل لازم يوصلوا للشات المفتوح.
//
// التريجر المنشور بيبعت إشارة `message_changed` فيها `{chat_id, seq, event}`
// **من غير صف الرسالة**. العميل كان بيدوّر على `msg` بس، فكل إشارة ترجع
// false → catchUp بعد ٥٠٠ مللي → والـcatchUp بيمشي على مؤشر `revision`،
// وتحديث رسالة قديمة `revision` بتاعها أقل من أعلى revision شفناه، فالرسالة
// ما بتتقراش أبدًا والنص بيفضل ظاهر (اتقاس على الجهاز: ٢١ ثانية لحد reload).
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_sync_state.dart';

void main() {
  test('إشارة فيها الصف: بنطبّقه على طول من غير شبكة', () {
    expect(
      MessageSyncState.actionFor(<String, dynamic>{
        'msg': <String, dynamic>{'seq': 5},
      }),
      MessageSignalAction.applyInline,
    );
  });

  test('إشارة فيها seq بس (شكل التريجر المنشور): قراءة مستهدفة', () {
    expect(
      MessageSyncState.actionFor(<String, dynamic>{
        'chat_id': 'chat-1',
        'seq': 42,
        'event': 'update',
      }),
      MessageSignalAction.readSeq,
      reason: 'من غير قراءة مستهدفة، تحديث رسالة قديمة بيضيع',
    );
  });

  test('إشارة من غير seq: مزامنة كاملة', () {
    expect(
      MessageSyncState.actionFor(<String, dynamic>{'chat_id': 'chat-1'}),
      MessageSignalAction.catchUp,
    );
  });

  test('حمولة مختصرة أو فاضية: مزامنة كاملة', () {
    expect(MessageSyncState.actionFor(null), MessageSignalAction.catchUp);
    expect(
      MessageSyncState.actionFor(<String, dynamic>{'truncated': true}),
      MessageSignalAction.catchUp,
    );
  });
}
