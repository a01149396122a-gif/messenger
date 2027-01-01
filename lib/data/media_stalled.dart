/// الرفع وقف في النص: مفيش بايت مشي من الملف لفترة.
///
/// ليه ده نوع لوحده ومش `SocketException`: السوكت ممكن يفضل مفتوح
/// والطلب معلّق (شبكة اتنقلت من واي فاي لـ٤G، أو الواي فاي شغال بس
/// مفيش إنترنت). من غير ما نكتشف الوقفة دي، الرفع بيفضل معلّق للأبد:
/// الشريط بيقف عند نسبة وخلاص، والطابور كله بيتقفل وراه.
///
/// ملف لوحده من غير أي import عشان يتقرأ من `offline_error` ومن
/// `media_storage` ومن الويب من غير أي دورة.
class MediaStalled implements Exception {
  const MediaStalled(this.seconds);

  /// المدة اللي عدّت من غير أي تقدّم، بالثواني.
  final int seconds;

  @override
  String toString() => 'media upload stalled for ${seconds}s';
}
