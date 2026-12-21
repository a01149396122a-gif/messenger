import 'dart:async';

import 'package:flutter/material.dart';

import '../design/app_design.dart' show activeDesign, activeMotion;
import '../theme/design_tokens.dart';

/// ============================================================================
/// الشريط الداخلي الواحد.
///
/// كل التنبيهات اللي بتظهر جوه التطبيق (رسالة جديدة، إشارة، تفاعل، حالة،
/// أوفلاين/طابور، تحديث) ليها نفس السطح بالحرف:
///
/// * كارت استدارة 16، حد 1px، وشريط جانبي 3px بلون primary عند البداية.
/// * أفاتار 40 (صورة الشخص، أو دايرة 40 بأيقونة النوع للتنبيهات النظامية).
/// * معاينة سطر واحد، والوقت في الآخر جوه Directionality.ltr.
/// * دخول [AppMotion.normal] بمنحنى [AppMotion.enterCurve]، ثبات
///   [AppMotion.stripHold]، وخروج [AppMotion.fast] بمنحنى [AppMotion.exitCurve].
///
/// مفيش لوب ولا نبض هنا: الشريط بيظهر مرة، يثبت، ويخرج — ولو مفتاح قفل
/// الحركة متفعّل بيظهر ويختفي على طول من غير أي إطار متحرك.
/// ============================================================================

/// أنواع الشرائط الداخلية. النوع بيحدد أيقونة الأفاتار الافتراضية بس،
/// والسطح واحد لكلهم.
enum InnerStripKind {
  /// رسالة جديدة وصلت.
  message,

  /// إشارة/تنبيه (زي «بيكتب…»).
  signal,

  /// تفاعل على رسالة.
  reaction,

  /// حالة (حالة محادثة أو حالة شخص).
  status,

  /// أوفلاين أو طابور إرسال.
  queue,

  /// تحديث (نسخة جديدة أو تقدّم رفع/تجهيز).
  update,
}

extension InnerStripKindIcon on InnerStripKind {
  IconData get icon => switch (this) {
        InnerStripKind.message => Icons.chat_bubble_outline,
        InnerStripKind.signal => Icons.graphic_eq,
        InnerStripKind.reaction => Icons.favorite_border,
        InnerStripKind.status => Icons.radio_button_checked,
        InnerStripKind.queue => Icons.cloud_off,
        InnerStripKind.update => Icons.system_update_alt,
      };
}

/// بيانات شريط واحد: مين/إيه، المعاينة، والوقت.
@immutable
class InnerStripData {
  const InnerStripData({
    required this.kind,
    required this.preview,
    required this.time,
    this.avatar,
    this.action,
    this.onAction,
    this.semanticLabel,
  });

  final InnerStripKind kind;

  /// سطر واحد بس — الزيادة بتتقص بـ…
  final String preview;

  /// الوقت اللي بيتعرض في الآخر جوه LTR (مثال: '10:24').
  final String time;

  /// صورة الشخص لو التنبيه من حد. null = دايرة 40 بأيقونة النوع.
  final Widget? avatar;

  /// إجراء اختياري جوه الشريط (زي «حاول تاني»). لازم يبقى هدفه 48.
  final Widget? action;

  final VoidCallback? onAction;
  final String? semanticLabel;
}

/// الشكل نفسه: كارت واحد لكل الأنواع.
class InnerStrip extends StatelessWidget {
  const InnerStrip({super.key, required this.data});

  final InnerStripData data;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // استدارة الكارت: 16 (Radii.lg في مقياس التوكنز).
    final radius = context.radii.lg;
    final border = context.sizes.borderWidth;

    final content = Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.border, width: border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        // Stack بدل IntrinsicHeight: الشريط الجانبي بياخد الارتفاع كله
        // (ومعاه ارتفاع النص لو تكبير الخط كبّره) من غير قياس داخلي
        // مكلّف جوه كل صف من القايمة.
        child: Stack(
          children: <Widget>[
            // الشريط الجانبي: أول حاجة في البداية (يمين في RTL).
            PositionedDirectional(
              start: Space.u0,
              top: Space.u0,
              bottom: Space.u0,
              width: Space.u3,
              child: ColoredBox(color: colors.primary),
            ),
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: Space.u3 + context.spacing.sm,
                end: context.spacing.sm,
                top: context.spacing.sm,
                bottom: context.spacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  _Avatar(data: data),
                  SizedBox(width: context.spacing.sm),
                  Expanded(
                    child: Text(
                      data.preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.bodyMedium
                          ?.copyWith(color: colors.textPrimary),
                    ),
                  ),
                  SizedBox(width: context.spacing.xs),
                  // الوقت أرقام لاتينية: اتجاهه ثابت من الشمال لليمين
                  // حتى لو الشريط كله عربي.
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      data.time,
                      maxLines: 1,
                      style: context.typography.meta
                          .copyWith(color: colors.textSecondary),
                    ),
                  ),
                  if (data.action != null) ...<Widget>[
                    SizedBox(width: context.spacing.xs),
                    data.action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final label = data.semanticLabel;
    if (label == null && data.onAction == null) return content;
    return Semantics(
      container: true,
      label: label,
      button: data.onAction != null,
      onTap: data.onAction,
      child: content,
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.data});

  final InnerStripData data;

  @override
  Widget build(BuildContext context) {
    final size = context.sizes.avatarSm;
    final avatar = data.avatar;
    if (avatar != null) {
      return SizedBox(width: size, height: size, child: avatar);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(
        data.kind.icon,
        size: context.sizes.iconMd,
        color: context.colors.primary,
      ),
    );
  }
}

/// شريط بيظهر لوحده فوق أي شاشة، ويثبت، ويخرج.
///
/// [hold] بياخد [AppMotion.stripHold] افتراضيًا.
class InnerStripHost extends StatefulWidget {
  const InnerStripHost({
    super.key,
    required this.data,
    this.hold,
    this.onDone,
  });

  final InnerStripData data;
  final Duration? hold;
  final VoidCallback? onDone;

  @override
  State<InnerStripHost> createState() => _InnerStripHostState();
}

class _InnerStripHostState extends State<InnerStripHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late final CurvedAnimation _fade;
  Timer? _holdTimer;
  bool _done = false;

  /// المفتاح الواحد: من [activeDesign] مباشرة، مش من الثيم.
  AppMotion get _motion => activeMotion;

  @override
  void initState() {
    super.initState();
    _fade = CurvedAnimation(
      parent: _controller,
      curve: _motion.enterCurve,
      reverseCurve: _motion.exitCurve,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted) return;
    final motion = _motion;
    if (motion.locked) {
      // الحركة مقفولة: مفيش إطار متحرك، الشريط بيظهر كامل على طول.
      _controller.value = 1;
      _finishAfter(motion.stripHold);
      return;
    }
    _controller.duration = motion.normal;
    _controller.forward();
    _finishAfter(motion.normal + motion.stripHold);
  }

  void _finishAfter(Duration delay) {
    _holdTimer?.cancel();
    _holdTimer = Timer(delay, _leave);
  }

  Future<void> _leave() async {
    if (!mounted || _done) return;
    final motion = _motion;
    if (motion.locked) {
      _done = true;
      widget.onDone?.call();
      return;
    }
    _controller.duration = motion.fast;
    await _controller.reverse();
    if (!mounted) return;
    _done = true;
    widget.onDone?.call();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _fade.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strip = Padding(
      padding: EdgeInsets.symmetric(horizontal: context.spacing.md),
      child: InnerStrip(data: widget.data),
    );
    if (_motion.locked) return strip;
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.08),
          end: Offset.zero,
        ).animate(_fade),
        child: strip,
      ),
    );
  }
}

/// بيحط شريط فوق الشاشة الحالية ويشيله لوحده.
///
/// بيرجع لما الشريط يخلص (ظهر + ثبت + خرج)، عشان اللي بينده يقدر ينتظر.
Future<void> showInnerStrip(
  BuildContext context,
  InnerStripData data, {
  Duration? hold,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return Future<void>.value();
  final completer = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      top: MediaQuery.paddingOf(context).top + Space.u8,
      left: Space.u0,
      right: Space.u0,
      child: Material(
        color: Colors.transparent,
        child: InnerStripHost(
          data: data,
          hold: hold,
          onDone: () {
            if (entry.mounted) entry.remove();
            if (!completer.isCompleted) completer.complete();
          },
        ),
      ),
    ),
  );
  overlay.insert(entry);
  return completer.future;
}
