import 'dart:async';

import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/settings/timeouts.dart';
import '../../data/account_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// بوابة حالة الحساب: بتتحط فوق كل شاشات التطبيق (زي بوابة القفل).
///
/// - **محظور**: غطاء كامل بيقفل التطبيق ويقول السبب والخطوة اللي بعدها.
/// - **معلَّق**: شريط فوق الشاشة بيقول إن الحساب قراءة بس، والمحتوى بيفضل
///   شغّال تحته (القراءة مسموحة فعلًا على السيرفر).
///
/// الحالة نفسها جاية من `my_account_state()`؛ المنع الفعلي (إرسال، إنشاء
/// محادثة، رفع ميديا) مطبَّق بسياسات على السيرفر، والشاشة دي بتشرح الوضع
/// بس — مش هي الحارس.
class AccountStateGate extends StatefulWidget {
  const AccountStateGate({super.key, required this.child});

  final Widget child;

  @override
  State<AccountStateGate> createState() => _AccountStateGateState();
}

class _AccountStateGateState extends State<AccountStateGate> {
  @override
  void initState() {
    super.initState();
    // بعد أول إطار: فحص الحظر مش شرط لرسم القايمة، وكان بيبعت طلب في نفس
    // لحظة طلب القايمة على شبكة مشغولة. السيرفر هو اللي بيمنع المحظور من
    // أي حاجة أصلاً — دي بوابة عرض بس.
    // بنستنى الجلسة الأول: `refresh()` قبل ما الجلسة تترجع بيطلع بمفتاح
    // anon، و`my_account_state` ممنوحة لـ`authenticated` بس → 42501 →
    // الحالة تفضل active للأبد. لو مفيش جلسة خالص (شاشة الدخول) مفيش طلب.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Supabase مش مهيّأ في التستات (وفيه بيئات بتفتح الشاشة قبل
      // `Supabase.initialize`). قبل كده الوصول المباشر كان بيرمي assertion
      // ويسقّط الشاشة كلها — بوابة الحساب كانت بتقع في ٧ تستات كانت خضرا
      // على الأساس. مفيش عميل = مفيش فحص، وده سلوك آمن.
      SupabaseClient? client;
      try {
        client = Supabase.instance.client;
      } catch (_) {
        return;
      }
      final auth = client.auth;
      if (auth.currentSession == null) {
        try {
          await auth.onAuthStateChange
              .firstWhere((AuthState e) => e.session != null)
              .timeout(Timeouts.sessionWait);
        } catch (_) {
          return;
        }
      }
      if (mounted) unawaited(AccountStateService.instance.refresh());
    });
  }

  @override
  Widget build(BuildContext context) {
    final AccountStateService service = AccountStateService.instance;
    return ValueListenableBuilder<AccountState>(
      valueListenable: service.state,
      builder: (BuildContext context, AccountState state, Widget? _) {
        final bool banned = state == AccountState.banned;
        return Stack(
          children: <Widget>[
            ExcludeSemantics(
              excluding: banned,
              child: TickerMode(enabled: !banned, child: widget.child),
            ),
            if (state == AccountState.suspended)
              PositionedDirectional(
                top: Space.u0,
                start: Space.u0,
                end: Space.u0,
                child: _SuspendedBanner(onRefresh: service.refresh),
              ),
            if (banned)
              Positioned.fill(
                child: Material(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  child: _BannedScreen(onRefresh: service.refresh),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SuspendedBanner extends StatelessWidget {
  const _SuspendedBanner({required this.onRefresh});

  final Future<AccountState> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u8,
          Space.u8,
          Space.u8,
        ),
        color: context.colors.warning.withValues(alpha: Opacities.a16),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.pause_circle_outline_rounded,
              size: Sizes.iconMd,
              color: context.colors.warning,
            ),
            const SizedBox(width: Space.u8),
            Expanded(
              child: Text(
                'حسابك معلَّق — تقدر تقرا بس، مش هتقدر تبعت ولا تنشئ.',
                style: context.texts.bodySmall
                    ?.copyWith(color: context.colors.textPrimary),
              ),
            ),
            IconButton(
              tooltip: 'حدّث الحالة',
              onPressed: () => unawaited(onRefresh()),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _BannedScreen extends StatelessWidget {
  const _BannedScreen({required this.onRefresh});

  final Future<AccountState> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(Space.u24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.block_rounded,
                size: Sizes.iconHero,
                color: context.colors.danger,
              ),
              const SizedBox(height: Space.u16),
              Text(
                'حسابك محظور',
                textAlign: TextAlign.center,
                style: context.texts.titleLarge,
              ),
              const SizedBox(height: Space.u8),
              Text(
                'الحظر بيمنع الإرسال وإنشاء المحادثات ورفع الميديا. '
                'لو ده مش مقصود، كلّم الدعم من رقم التطبيق.',
                textAlign: TextAlign.center,
                style: context.texts.bodyMedium
                    ?.copyWith(color: context.colors.textSecondary),
              ),
              const SizedBox(height: Space.u24),
              TextButton.icon(
                onPressed: () => unawaited(onRefresh()),
                icon: const Icon(Icons.refresh_rounded, size: Sizes.iconMd),
                label: const Text('حدّث الحالة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
