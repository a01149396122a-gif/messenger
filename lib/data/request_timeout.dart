/// طلب شبكة عدّت مهلته من غير رد.
///
/// مش نفس `TimeoutException` العادي: ده بيطلع من [TimedHttpClient] اللي
/// بيلف كل نداءات Supabase، ومقصود إنه **يتعرف** كحالة شبكة (يرجع
/// للطابور ويتعاد) وفي نفس الوقت يقول للمستخدم السبب الصح: السيرفر
/// ماردّش، مش إن مفيش نت عنده.
class RequestTimeout implements Exception {
  const RequestTimeout(this.method, this.path, this.timeout);

  final String method;
  final String path;
  final Duration timeout;

  /// الرسالة اللي بتوصل للمستخدم.
  static const String message = 'الشبكة بطيئة — جرّب تاني.';

  @override
  String toString() =>
      'RequestTimeout: $method $path بعد ${timeout.inSeconds} ثانية';
}
