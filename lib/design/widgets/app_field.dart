import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// حقل الإدخال الواحد في التطبيق: كبسولة ارتفاعها 52، أيقونة اختيارية،
/// وحالة تركيز واضحة (حد بلون العلامة أتخن من العادي).
class AppField extends StatefulWidget {
  const AppField({
    super.key,
    this.controller,
    this.hintText,
    this.leadingIcon,
    this.trailing,
    this.focusRing = false,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
    this.errorText,
    this.focusNode,
    this.inputFormatters,
    this.semanticLabel,
    this.minHeight,
    this.textStyle,
  });

  final TextEditingController? controller;
  final String? hintText;
  final IconData? leadingIcon;

  /// عنصر في آخر الحقل (زرار إظهار كلمة السر مثلًا).
  final Widget? trailing;

  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool enabled;

  /// حلقة التركيز: خط أكسنت سميك وقت الكتابة. حقول البحث في واتساب مالهاش
  /// حلقة — بتبقى حدود رفيعة بلون الأكسنت. الشاشات اللي عايزة السلوك
  /// القديم تسيبها true.
  final bool focusRing;
  final bool autofocus;

  /// رسالة خطأ تحت الحقل؛ وجودها بيغيّر لون الحد.
  final String? errorText;

  final FocusNode? focusNode;
  final List<TextInputFormatter>? inputFormatters;
  final String? semanticLabel;

  /// أقل ارتفاع للحقل. null = [fieldHeight] (52). حقول البحث في واتساب
  /// ارتفاعها 40 (ك-٣ / م-١)، فبتمرّر الرقم ده.
  final double? minHeight;

  /// ستايل نص الحقل. null = [typography.body]. حقل البحث نصّه 15 في قايمة
  /// الدردشات و14 جوه المحادثة.
  final TextStyle? textStyle;

  /// 52 = 48 + 4: مفيش خطوة 52 في سلّم المسافات، فبتتكوّن من توكنز.
  static const double fieldHeight = Space.u48 + Space.u4;

  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  late final FocusNode _node = widget.focusNode ?? FocusNode();
  late final bool _ownsNode = widget.focusNode == null;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (_focused == _node.hasFocus) return;
    setState(() => _focused = _node.hasFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChange);
    if (_ownsNode) _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    final hasError = widget.errorText != null;
    // التركيز بيبان بحد رفيع بلون أهدى، مش بحلقة أكسنت سميكة: الحقل
    // كبسولة معبّاة، والتسميك وقت التركيز كان بيقلب شكلها لصندوق.
    final borderColor = hasError
        ? tokens.danger
        : _focused
            ? (widget.focusRing
                ? tokens.primary
                : context.p.accent.withValues(alpha: Opacities.a40))
            : tokens.border;
    // الحلقة السميكة اختيارية: الافتراضي حد رفيع بلون أهدى، و[focusRing]
    // بيرجّع الحلقة القديمة للحقول اللي عايزة تنبيه أقوى.
    final borderWidth = (hasError || (_focused && widget.focusRing))
        ? Sizes.borderWidth + Sizes.borderWidth
        : Sizes.borderWidth;

    // الاتجاه والمحاذاة بيتحددوا صريح من اتجاه الواجهة بدل ما نسيبهم
    // null: النص العربي في حقل اتجاهه مش صريح كان بيتقص من اليمين في
    // بعض الأماكن، والحقل لازم يفضل صح لو التطبيق بقى LTR يوم من الأيام.
    final textDirection = Directionality.of(context);
    // start بدل right/left: نفس النتيجة بالظبط في الاتجاهين (start بيتحل
    // باتجاه النص نفسه)، لكنها بتفضل صح لو الاتجاه اتغيّر، وبتفضل محاذاة
    // «بداية النص» مش محاذاة فيزيائية.
    const textAlign = TextAlign.start;

    final field = Container(
      constraints: BoxConstraints(minHeight: widget.minHeight ?? AppField.fieldHeight),
      decoration: BoxDecoration(
        // تعبئة الكبسولة: خلفية الكارت أفتح من خلفية الشاشة، فالكبسولة
        // بتبان معبّاة زي شريط بحث واتساب بدل ما تكون حبر على ورق.
        color: tokens.card,
        borderRadius: BorderRadiusDirectional.circular(Radii.pill),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.u16,
        vertical: Space.u4,
      ),
      child: Row(
        children: <Widget>[
          if (widget.leadingIcon != null) ...<Widget>[
            Icon(
              widget.leadingIcon,
              size: Sizes.iconMd,
              color: _focused ? tokens.primary : tokens.textSecondary,
            ),
            const SizedBox(width: Space.u8),
          ],
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _node,
              enabled: widget.enabled,
              autofocus: widget.autofocus,
              obscureText: widget.obscureText,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              inputFormatters: widget.inputFormatters,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              cursorColor: tokens.primary,
              textDirection: textDirection,
              textAlign: textAlign,
              style: (widget.textStyle ?? typography.body).copyWith(
                color: widget.enabled ? tokens.textPrimary : tokens.textDisabled,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                // الحقل بيرسم الكبسولة بنفسه، فكل حدود الـTextField مقفولة
                // (ثيم التطبيق بيحط حدود للحقول، ولو سيبناهم بيطلع حد جوه حد).
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
                hintText: widget.hintText,
                hintStyle: (widget.textStyle ?? typography.body)
                    .copyWith(color: tokens.textSecondary),
                contentPadding: const EdgeInsets.symmetric(vertical: Space.u10),
                counterText: '',
              ),
            ),
          ),
          if (widget.trailing != null) ...<Widget>[
            const SizedBox(width: Space.u8),
            widget.trailing!,
          ],
        ],
      ),
    );

    final Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        field,
        if (hasError)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.u16,
              top: Space.u4,
            ),
            child: Semantics(
              liveRegion: true,
              child: Text(
                widget.errorText!,
                style: typography.caption.copyWith(color: tokens.danger),
              ),
            ),
          ),
      ],
    );

    // مفيش `textField: true` هنا: الـ`TextField` جوّه بيعرّف نفسه كحقل نص،
    // والـSemantics اللي فوق كانت بتضيف **عقدة تانية** بنفس الليبل (قارئ
    // الشاشة كان بيقول «حقل نص، دوّر على محادثة أو رسالة» مرتين، وواحدة
    // منهم بتتقري معطّلة لأن العقدة الخارجية مالهاش إجراءات تحرير).
    //
    // وكمان: لما الليبل هو نفسه الـhint، مفيش داعي لأي غلاف — الـTextField
    // بيعلن الـhint بنفسه، والغلاف كان بيخلي الليبل يتكرر مرتين في نفس
    // العقدة («…\n…»). الغلاف بيفضل بس لما يكون فيه ليبل مختلف فعلًا
    // (زي «الرقم السري» على حقل نقط).
    final String? explicitLabel = widget.semanticLabel;
    return (explicitLabel == null || explicitLabel == widget.hintText)
        ? content
        : Semantics(label: explicitLabel, child: content);
  }
}
