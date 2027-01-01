import 'dart:io';

import 'package:flutter/foundation.dart';

/// نوع الشبكة اللي المكالمة ماشية عليه.
///
/// ليه محتاجينه: على بيانات الموبايل في مصر (Symmetric NAT / CGNAT) الاتصال
/// المباشر بين الجهازين بيفشل غالبًا، والانتظار ٣ ثواني لحد ما نضيف السيرفر
/// الوسيط معناه رنين أطول ومكالمات بتفشل. على الواي فاي الاتصال المباشر
/// شغال عادة، فبنبدأ بيه عشان نوفّر كوتة TURN.
enum CallNetworkKind { wifi, cellular, unknown }

/// أسماء الواجهات على أندرويد: rmnet/ccmni/pdp = بيانات موبايل،
/// wlan/ap = واي فاي. على iOS الأسماء مش ثابتة، فبنرجع unknown وبنسيب
/// السلوك القديم (STUN الأول وبعدها TURN).
const List<String> _cellularPrefixes = <String>[
  'rmnet',
  'ccmni',
  'pdp',
  'wwan',
  'clat',
  'v4-rmnet',
];

const List<String> _wifiPrefixes = <String>[
  'wlan',
  'ap0',
  'ap1',
  'swlan',
  'eth',
  'en0',
];

CallNetworkKind networkKindFromNames(Iterable<String> names) {
  var sawWifi = false;
  var sawCellular = false;
  for (final raw in names) {
    final name = raw.toLowerCase();
    // أندرويد بيسيب `rmnet_data0` شغالة والواي فاي متوصل، فالقاعدة القديمة
    // (أول `rmnet` = بيانات) كانت بتحوّل معظم الأجهزة لبيانات موبايل،
    // وبالتالي relay إجباري وكل المكالمات عدّت على TURN. الواي فاي بيغلب.
    if (!sawWifi) {
      for (final prefix in _wifiPrefixes) {
        if (name.startsWith(prefix)) {
          sawWifi = true;
          break;
        }
      }
    }
    if (!sawCellular) {
      for (final prefix in _cellularPrefixes) {
        if (name.startsWith(prefix)) {
          sawCellular = true;
          break;
        }
      }
    }
  }
  if (sawWifi) return CallNetworkKind.wifi;
  return sawCellular ? CallNetworkKind.cellular : CallNetworkKind.unknown;
}

/// بيقرا واجهات الشبكة الحالية. أي فشل = unknown (السلوك الافتراضي).
Future<CallNetworkKind> detectCallNetwork() async {
  if (kIsWeb) return CallNetworkKind.unknown;
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
    );
    return networkKindFromNames(interfaces.map((i) => i.name));
  } catch (_) {
    return CallNetworkKind.unknown;
  }
}

/// إعدادات ICE للمكالمة.
@immutable
class CallIcePolicy {
  const CallIcePolicy({
    required this.kind,
    required this.relayOnly,
  });

  final CallNetworkKind kind;

  /// بنجبر كل الترافيك يعدّي على السيرفر الوسيط من أول لحظة.
  final bool relayOnly;

  /// على بيانات الموبايل بنبدأ relay مباشرة: مفيش فايدة من انتظار اتصال
  /// مباشر معروف إنه هيفشل، والانتظار بيطوّل الرنين.
  ///
  /// [hasTurnServers]: relay إجباري **بس** لو فيه سيرفر وسيط فعلًا. لما
  /// الكوتة تخلص و`ice-servers` يرجّع STUN بس، الاتصال الوسيط بيتبني بقائمة
  /// سيرفرات فاضية وكل مكالمة بتفشل بعد ~١٣ ثانية — أسوأ من محاولة مباشرة.
  factory CallIcePolicy.forNetwork(
    CallNetworkKind kind, {
    required bool hasTurnServers,
  }) {
    return CallIcePolicy(
      kind: kind,
      relayOnly: kind == CallNetworkKind.cellular && hasTurnServers,
    );
  }

  /// نص قصير للشاشة/التشخيص.
  String get labelAr => switch (kind) {
        CallNetworkKind.cellular => 'بيانات موبايل',
        CallNetworkKind.wifi => 'واي فاي',
        CallNetworkKind.unknown => 'شبكة غير معروفة',
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'kind': kind.name,
        'relay_only': relayOnly,
      };
}

/// قرار إعادة محاولة الاتصال لما الـconnectionState يبقى failed.
///
/// بنعيد مرة واحدة بس (بعدد محاولات محدود) وبعدها بنقفل برسالة واضحة، عشان
/// المكالمة ما تفضلش معلّقة والمستخدم يستنى من غير سبب.
bool shouldRetryIce({
  required int attempts,
  required int maxAttempts,
  required bool callStillOpen,
}) {
  if (!callStillOpen) return false;
  return attempts < maxAttempts;
}
