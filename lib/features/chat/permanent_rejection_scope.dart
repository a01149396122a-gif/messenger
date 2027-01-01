import '../../data/outbox.dart';

/// الـ`clientMsgId`s اللي لازم تتشال لما إرسال ينجح في [chatId].
///
/// **مربوط بالشات، مش بالتطبيق:** الرفض الدائم (42501/403) صلاحية على
/// المحادثة نفسها — «مش عضو»، «محظور»، «الحساب موقوف في الجروب ده». نجاح
/// إرسال في محادثة تانية مش دليل إن السبب زال هنا؛ مسحه كان بيخفّي رسالة
/// مرفوضة من غير ما حد يحلها.
///
/// الدالة بحتة عن قصد: الحالة اللي عايزين نمنعها (رفض في شات أ + إرسال ناجح
/// في شات ب) بتتكتب كتست من غير واجهة ولا طابور حقيقي.
List<String> stalePermanentRejectionIds({
  required String chatId,
  required List<OutboxItem> items,
}) =>
    items
        .where((OutboxItem e) => e.chatId == chatId && e.permanentError != null)
        .map((OutboxItem e) => e.clientMsgId)
        .toList(growable: false);
