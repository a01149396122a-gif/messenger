import '../design/numerals.dart';
import 'privacy_presence_cache.dart';

/// حالة الطرف التاني: "متصل الآن" ولا "آخر ظهور ...".
///
/// مفيش websocket presence هنا: PresenceService بتنادي touch_last_seen كل
/// ٥ دقايق طول ما التطبيق مفتوح، فآخر ظهور أحدث من [presenceOnlineWindow]
/// معناه إن التطبيق مفتوح دلوقتي. أرخص وأبسط من قناة حضور، ومش بيزوّد
/// رسايل على الريل تايم.
class PresenceStatus {
  const PresenceStatus({required this.online, required this.label});

  /// التطبيق مفتوح دلوقتي (آخر نبضة جوه النافذة).
  final bool online;

  /// النص الجاهز للعرض — فاضي لو مفيش معلومة عن آخر ظهور.
  final String label;

  bool get known => label.isNotEmpty;

  static const PresenceStatus unknown = PresenceStatus(online: false, label: '');
}

/// النافذة لازم تكون أطول من نبضة `PresenceService.interval`.
///
/// النبضة بقت كل ٥ دقايق (كانت ٢٠ ثانية)، والنافذة فضلت ٦٠ ثانية، فمستخدم
/// مفتوح عنده التطبيق كان بيبان «آخر ظهور قبل ٤ دقايق» بدل «متصل الآن»
/// في أغلب الوقت — النافذة كانت أقصر من الفترة بين نبضتين.
///
/// ٥ دقايق + دقيقة سماحية لتأخير الشبكة. التكلفة: اللي بيقفل التطبيق
/// بالقوة بيفضل ظاهر «متصل» لحد ٦ دقايق. أنضف من إن اللي فاتح يبان غايب.
const Duration presenceOnlineWindow = Duration(minutes: 6); // design-lint: ok (مؤقت أو مهلة، مش حركة)

/// بيحوّل آخر ظهور لنص عربي جاهز للعرض.
PresenceStatus presenceStatusOf(
  DateTime? lastSeen, {
  DateTime? now,
  bool? visible,
}) {
  // التبادل: اللي مخبّي آخر ظهوره مايشوفش آخر ظهور غيره. القيمة الافتراضية
  // من [PrivacyPresenceCache] (بتتحدّث مع إعدادات الخصوصية)، و[visible]
  // للتستات اللي عايزة تقرر بنفسها.
  final bool allowed = visible ?? !PrivacyPresenceCache.instance.hidesOthersPresence;
  if (!allowed) return PresenceStatus.unknown;
  if (lastSeen == null) return PresenceStatus.unknown;
  final current = now ?? DateTime.now();
  final diff = current.difference(lastSeen);
  // ساعة الجهاز ممكن تكون ورا السيرفر بلحظات — بنعتبرها "متصل".
  if (diff < presenceOnlineWindow) {
    return const PresenceStatus(online: true, label: 'متصل الآن');
  }
  final minutes = diff.inMinutes;
  if (minutes < 60) {
    return PresenceStatus(online: false, label: 'آخر ظهور ${_minutes(minutes)}');
  }
  final hours = diff.inHours;
  if (hours < 24) {
    return PresenceStatus(online: false, label: 'آخر ظهور ${_hours(hours)}');
  }
  final days = diff.inDays;
  if (days > 30) {
    final at = lastSeen.toLocal();
    return PresenceStatus(
      online: false,
      label: 'آخر ظهور ${Ar.date(at)}',
    );
  }
  return PresenceStatus(online: false, label: 'آخر ظهور ${_days(days)}');
}

String _minutes(int n) {
  if (n <= 1) return 'قبل دقيقة';
  if (n == 2) return 'قبل دقيقتين';
  if (n <= 10) return 'قبل ${Ar.number(n)} دقايق';
  return 'قبل ${Ar.number(n)} دقيقة';
}

String _hours(int n) {
  if (n <= 1) return 'قبل ساعة';
  if (n == 2) return 'قبل ساعتين';
  if (n <= 10) return 'قبل ${Ar.number(n)} ساعات';
  return 'قبل ${Ar.number(n)} ساعة';
}

String _days(int n) {
  if (n <= 1) return 'أمس';
  if (n == 2) return 'قبل يومين';
  if (n <= 10) return 'قبل ${Ar.number(n)} أيام';
  return 'قبل ${Ar.number(n)} يوم';
}
