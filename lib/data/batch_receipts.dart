/// دُفعات إيصالات التسليم/القراءة في نداء واحد.
///
/// `markDelivered` لكل محادثة = كتابة على القاعدة، وتريجر `tg_message_seq`
/// بيمسك صف الشات لحد الـcommit — فسلسلة N محادثة بتبقى N معاملة بستنى
/// بعضها (mean ٢١٨ms · max ٧.٦ث في `pg_stat_statements`).
///
/// الدالة هنا اختيارية: مين ما بينفذهاش بيرجع للمسار القديم (محادثة
/// محادثة). كده العميل بيشتغل صح قبل ما الـrpc تتنشر على القاعدة.
abstract interface class BatchReceiptsRepository {
  /// بيرجّع `true` لو الدفعة اتنفذت في نداء واحد، و`false` لو الدالة مش
  /// موجودة على القاعدة (ساعتها اللي بينادي بيكمّل لوحده).
  ///
  /// [chatIds] و[seqs] بنفس الطول والترتيب.
  Future<bool> markDeliveredBatch({
    required List<String> chatIds,
    required List<int> seqs,
  });

  /// نفس الفكرة لإيصالات القراءة.
  Future<bool> markReadBatch({
    required List<String> chatIds,
    required List<int> seqs,
  });
}
