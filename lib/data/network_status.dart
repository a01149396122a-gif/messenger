import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// نوع الشبكة الحالي — بيستخدمه تحذير استهلاك الباقة في معاينة المرفقات.
///
/// الافتراضي «مش موبايل»: لو البلجن مش متاح أو رجّع قيم غير معروفة، منعرضش
/// تحذير كاذب.
class NetworkStatus {
  NetworkStatus({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  static final NetworkStatus instance = NetworkStatus();

  final Connectivity _connectivity;

  bool _isMobile = false;
  bool get isMobile => _isMobile;

  StreamSubscription<List<ConnectivityResult>>? _sub;

  /// بيقرا النوع مرة واحدة ويسمع التغييرات.
  Future<void> start() async {
    try {
      _isMobile = isMobileResult(await _connectivity.checkConnectivity());
    } catch (_) {
      _isMobile = false;
    }
    _sub ??= _connectivity.onConnectivityChanged.listen((results) {
      _isMobile = isMobileResult(results);
    });
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }

  /// موبايل بس (مش واي فاي ولا إيثرنت). خلط الاتنين (موبايل + واي فاي)
  /// بيتعامل كواي فاي عشان ما نزعجش المستخدم بتحذير مش صح.
  static bool isMobileResult(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet) ||
        results.contains(ConnectivityResult.vpn)) {
      return false;
    }
    return results.contains(ConnectivityResult.mobile);
  }
}
