import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app.dart' show ArabicCupertinoLocalizations;
import '../../data/remote_config_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/arabic_material_localizations.dart';

/// بوابة الصيانة: المالك بيوقف التطبيق من لوحة «إعدادات عن بعد» من غير APK.
///
/// قبل كده `maintenance.enabled` كان بيتكتب على السيرفر ومحدش بيقراه، فاللي
/// بيشغّل الصيانة فاكر إنه وقّف التطبيق وهو شغال.
///
/// القواعد:
///   * بتقفل **بس** على قراءة طازة من السيرفر بتقول `maintenance.enabled`،
///     وبعد ما نتأكد إن اللي قدامنا **مش** المالك. أي فشل قراءة (نت واقف،
///     مفيش جلسة، الجدول مش موجود) = التطبيق بيفتح عادي (fail-open).
///   * المالك بيدخل دايمًا (`is_app_owner`): هو اللي لازم يفتح التطبيق
///     ويطفّي الصيانة، فقفله برّه التطبيق معناه مفيش طريق للرجوع.
///   * أول ما الجلسة تتغيّر (دخول/خروج) بنعيد الفحص: مستخدم عادي دخل
///     وقت الصيانة بيتقفل عليه، والمالك اللي دخل بيتفتح له.
class MaintenanceGate extends StatefulWidget {
  const MaintenanceGate({
    super.key,
    required this.child,
    this.configLoader,
    this.ownerLoader,
    this.authChanges,
  });

  final Widget child;

  /// للتجربة: بديل قراءة الصف من السيرفر.
  final Future<RemoteConfig?> Function()? configLoader;

  /// للتجربة: بديل فحص المالك.
  final Future<bool?> Function()? ownerLoader;

  /// للتجربة: بديل حدث تغيّر الجلسة.
  final Stream<void>? authChanges;

  /// النص اللي بيتعرض لو المالك مبعتناش رسالة من اللوحة.
  static const String defaultMessage =
      'نجري تحديثاً سريعاً لتحسين التطبيق. جرّب تاني بعد شوية.';

  @override
  State<MaintenanceGate> createState() => _MaintenanceGateState();
}

class _MaintenanceGateState extends State<MaintenanceGate> {
  /// الرسالة المعروضة، أو `null` = التطبيق مفتوح.
  String? _message;

  bool _retrying = false;
  StreamSubscription<void>? _authSub;

  @override
  void initState() {
    super.initState();
    unawaited(_evaluate());
    _authSub = (widget.authChanges ?? _supabaseAuthChanges())
        .listen((_) => unawaited(_evaluate()));
  }

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    _authSub = null;
    super.dispose();
  }

  /// تغيّر الجلسة من Supabase. لو Supabase لسه ما اتهيّأتش (شاشة فشل إقلاع
  /// أو تست) بنرجع ستريم فاضي بدل ما نقع.
  Stream<void> _supabaseAuthChanges() {
    try {
      return Supabase.instance.client.auth.onAuthStateChange
          .map<void>((AuthState _) {});
    } catch (error) {
      debugPrint('maintenance: مفيش جلسة نتابعها — فحص واحد عند الإقلاع: $error');
      return Stream<void>.empty();
    }
  }

  Future<void> _evaluate({bool force = false}) async {
    RemoteConfig? config;
    try {
      config = widget.configLoader != null
          ? await widget.configLoader!()
          : await RemoteConfigService.instance.load(force: force);
    } catch (error) {
      debugPrint('maintenance: قراءة الإعدادات فشلت — التطبيق بيفتح: $error');
      config = null;
    }
    if (!mounted) return;
    // fail-open: مفيش إعدادات أو الصيانة مقفولة → التطبيق شغال.
    if (config == null || !config.maintenanceEnabled) {
      _show(null);
      return;
    }
    final bool? owner = await _isOwner();
    if (!mounted) return;
    // مش عارفين مين اللي قدامنا (مفيش جلسة/الدالة مش منشورة): منقفلش.
    if (owner != false) {
      _show(null);
      return;
    }
    _show(config.maintenanceMessage.isNotEmpty
        ? config.maintenanceMessage
        : MaintenanceGate.defaultMessage);
  }

  Future<bool?> _isOwner() async {
    try {
      return widget.ownerLoader != null
          ? await widget.ownerLoader!()
          : await RemoteConfigService.instance.isOwner();
    } catch (error) {
      debugPrint('maintenance: فحص المالك فشل — التطبيق بيفتح: $error');
      return null;
    }
  }

  void _show(String? message) {
    if (_message == message) return;
    setState(() => _message = message);
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await _evaluate(force: true);
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? message = _message;
    if (message == null) return widget.child;
    return MaintenanceApp(
      message: message,
      retrying: _retrying,
      onRetry: _retry,
    );
  }
}

/// شاشة الصيانة كاملة.
///
/// MaterialApp خاصة بيها: البوابة قاعدة فوق `MessengerApp` في `main.dart`،
/// فمفيش MaterialApp تحتها وقت القفل — نفس سبب `SetupNeededApp` و
/// `BootFailedApp` في `main.dart`.
class MaintenanceApp extends StatelessWidget {
  const MaintenanceApp({
    super.key,
    required this.message,
    this.retrying = false,
    this.onRetry,
  });

  /// رسالة الصيانة الجاية من السيرفر (`maintenance.message_ar`).
  final String message;

  final bool retrying;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      // الـdelegate بتاع Cupertino لازم يكون موجود: الشاشة بتعلن `ar`،
      // وفلاتر بيبلّغ «مفيش delegate بيدعم العربية» كـerror — الشاشة كانت
      // بتشتغل في الإصدار بس أي تست بيراقب الأخطاء كان بيفشل عليها.
      // نفس الـdelegate اللي `MessengerApp` و`main.dart` بيستخدموه.
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        ArabicMaterialLocalizations.delegate,
        ArabicCupertinoLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: Builder(
              builder: (BuildContext context) {
                final TextTheme texts = Theme.of(context).textTheme;
                return Center(
                  // السكرول عشان رسالة المالك الطويلة أو خط كبير ما يعملوش
                  // overflow على شاشة صغيرة.
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(Space.u28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.build_circle_outlined,
                          size: Sizes.iconDisplay,
                          color: context.colors.primary,
                        ),
                        const SizedBox(height: Space.u18),
                        Text(
                          'التطبيق تحت الصيانة',
                          style: texts.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: Space.u12),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: texts.bodyMedium,
                        ),
                        if (onRetry != null) ...<Widget>[
                          const SizedBox(height: Space.u18),
                          FilledButton.icon(
                            onPressed: retrying
                                ? null
                                : () => unawaited(onRetry!()),
                            icon: retrying
                                ? const SizedBox(
                                    width: Space.u16,
                                    height: Space.u16,
                                    // مؤشر صغير جوه الزرار.
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2, // design-lint: ok (سُمك مؤشر صغير)
                                    ),
                                  )
                                : const Icon(Icons.refresh),
                            label: Text(retrying ? 'بنجرّب…' : 'جرّب تاني'),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
