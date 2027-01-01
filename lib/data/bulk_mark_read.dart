/// «قراءة الكل»: نداء دفعة واحد، ولو مش متاح أو فشل — لوب تدريجي.
///
/// كان بيتبني على نداء سيرفر لكل محادثة غير مقروءة **بالتسلسل**: ٣٠ محادثة
/// = ٣٠ رحلة شبكة ورا بعض قبل ما القايمة تتحدّث، فالزرار بيبان «مش شغال».
///
/// [bulk] بيرجّع `true` لو الدفعة اتنفذت (نفس عقد
/// `BatchReceiptsRepository.markReadBatch`). أي `false` أو استثناء بيرجّعنا
/// للوب — **الفشل الجماعي ما يوقفش الشغل**.
Future<int> bulkMarkRead({
  required List<String> chatIds,
  required List<int> seqs,
  required Future<bool> Function(List<String> chatIds, List<int> seqs)? bulk,
  required Future<int> Function(String chatId) single,
}) async {
  if (chatIds.isEmpty) return 0;
  if (bulk != null && seqs.length == chatIds.length) {
    try {
      if (await bulk(chatIds, seqs)) return chatIds.length;
    } catch (_) {
      // الدالة مش منشورة أو الشبكة رمت: بنكمّل واحد واحد.
    }
  }
  var done = 0;
  for (final String id in chatIds) {
    try {
      // ٠ = السيرفر ما سجّلش حاجة، فما نعدّهاش نجاح.
      if (await single(id) > 0) done++;
    } catch (_) {
      // محادثة فشلت ما توقفش الباقي.
    }
  }
  return done;
}
