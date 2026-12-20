import '../utils/wa_time_format.dart';
import 'app_time.dart';

/// حالة الطرف التاني: «متصل الآن» ولا «آخر ظهور <وقت حقيقي>».
///
/// مفيش websocket presence هنا: PresenceService بتنادي touch_last_seen كل
/// 20 ثانية طول ما التطبيق مفتوح، فآخر ظهور أحدث من [presenceOnlineWindow]
/// معناه إن التطبيق مفتوح دلوقتي.
///
/// **مفيش وقت نسبي خالص** (قرار صاحب المشروع): آخر ظهور بيتكتب بالساعة زي
/// «آخر ظهور اليوم الساعة 9:42 م»، مش «قبل 5 دقايق».
class PresenceStatus {
  const PresenceStatus({required this.online, required this.label});

  /// التطبيق مفتوح دلوقتي (آخر نبضة جوه النافذة).
  final bool online;

  /// النص الجاهز للعرض — فاضي لو مفيش معلومة عن آخر ظهور.
  final String label;

  bool get known => label.isNotEmpty;

  static const PresenceStatus unknown = PresenceStatus(online: false, label: '');
}

/// 20 ثانية نبضة × 3 = 60 ثانية: بتغطي تأخير شبكة بسيط من غير ما حد
/// يبان متصل وهو قافل التطبيق من زمان.
const Duration presenceOnlineWindow = Duration(seconds: 60);

/// بيحوّل آخر ظهور لنص جاهز للعرض — وقت حقيقي من [WaTimeFormat].
PresenceStatus presenceStatusOf(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return PresenceStatus.unknown;
  final current = now ?? DateTime.now();
  final diff = current.difference(lastSeen);
  // ساعة الجهاز ممكن تكون ورا السيرفر بلحظات — بنعتبرها «متصل».
  if (diff < presenceOnlineWindow) {
    return const PresenceStatus(online: true, label: 'متصل الآن');
  }
  final label = WaTimeFormat.formatPresence(
    state: WaPresenceState.offline,
    lastSeen: lastSeen,
    now: current,
    config: AppTime.config,
  );
  return PresenceStatus(online: false, label: label ?? '');
}
