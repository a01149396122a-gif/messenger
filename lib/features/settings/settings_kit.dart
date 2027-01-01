import 'package:flutter/material.dart';

import '../../theme/tokens.dart';
import '../../design/widgets/rs_chevron.dart';
import '../../design/widgets/wa_switch.dart';

/// مقاسات قالب الإعدادات اللي مش في شبكة المسافات (56 أقل ارتفاع لصف
/// الراديو، 66 مسافة بداية الفاصل، 48/60 أقل ارتفاع لصف الإعدادات).
const double _radioMinHeight = 56;
const double _dividerIndent = 66;

/// ارتفاع صف الإعدادات من مرجع واتساب (القسم س-2): **48** لصف بسطر واحد
/// و**60** لصف بسطرين.
///
/// الاتنين **حد أدنى** مش ارتفاع ثابت: الصف اللي شرحه 3 سطور (زي «انضم إلى
/// الإصدار التجريبي») بياخد ارتفاعه الطبيعي ويكبر، مش بيتقص.
const double _rowMinHeightOneLine = 48;
const double _rowMinHeightTwoLine = 60;

/// حشو الصف رأسيًا: 8 (`padding: 8px 16px 8px 0` في س-2).
///
/// سطر العنوان 24 + 8 فوق + 8 تحت = 40، أقل من 48 — فالحد الأدنى هو اللي
/// بيحدد ارتفاع الصف بسطر واحد. بسطرين: 24 + 18.5 + 16 = 58.5، فالحد
/// الأدنى 60 هو اللي بيحكم.
const double _rowVerticalPadding = Space.u8;

/// ارتفاع بلوك التحميل — أكبر من صف واحد عشان يمثل صف بسطرين وهو لسه
/// بيتحمّل (مش صف حقيقي، فمش داخل حساب ارتفاع الصف).
const double _tileMinHeight = 64;

/// أرقام صف الإعدادات من الـAPK (نفس أرقام `settings_widgets.dart`):
/// حشو 24 أفقي (`0x7f070f85`) و16 رأسي (`0x7f070f89`)، عنوان 16sp
/// (ستايل `0x7f150401`)، شرح 14sp (ستايل `0x7f150400`) + 3dp، وأيقونة
/// 24dp بلون النص الثانوي (`app:0x7f040738="?0x7f0409c2"`).
const EdgeInsetsDirectional _rowPadding = EdgeInsetsDirectional.symmetric(
  horizontal: SettingsType.rowHorizontalPadding,
);

/// سطر الشرح: 14sp + 3dp = 17dp، بس **بحد أدنى** يفصل الحروف العربية.
///
/// `(14+3)/14 = 1.21` كان بيطلع صندوق السطر أقصر من ارتفاع الحروف العربية
/// (الألف والهمزة والشدّة بتطلع فوق الصندوق)، فالسطر كان بيتراكب على الصف
/// اللي فوقه في شاشة الإشعارات. 1.32 هو نفس الـ17dp تقريبًا بصريًا مع مساحة
/// كافية للحروف.
const double _subtitleLineHeight = 1.32;

/// قالب شاشات الإعدادات الفرعية (مواصفة ٥): عنوان قسم، كارت، صف، سويتش،
/// راديو، وهيكل تحميل.
///
/// ليه ملف جديد ومش `settings_widgets.dart`؟ لأن الشاشات دي بتستخدم بنية
/// الموجة الجديدة (مربع أيقونة 36×36، فواصل indent 66، سويتش ذهبي)، والملف
/// المشترك ملك شاشات تانية شغالة على نفس الوقت — فالتغيير فيه كان هيغيّر
/// شكل شاشات مش من شغلي.
class SettingsKitLabel extends StatelessWidget {
  const SettingsKitLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: Space.u16,
        end: Space.u16,
        top: Space.u16,
        bottom: Space.u8,
      ),
      child: Text(
        text,
        style: context.typography.sectionHeader.copyWith(
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

/// كارت قسم: صفوف بفواصل رفيعة، بحد وظل من التوكنز.
class SettingsKitCard extends StatelessWidget {
  const SettingsKitCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: Sizes.dividerThickness,
            thickness: Sizes.dividerThickness,
            indent: _dividerIndent,
            endIndent: Space.u16,
            color: context.colors.border,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: Space.u16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.r16),
          boxShadow: context.shadows.card,
        ),
        child: Material(
          color: context.colors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.r16),
            side: BorderSide(
              color: context.colors.border,
              width: Sizes.borderWidth,
            ),
          ),
          child: Column(children: rows),
        ),
      ),
    );
  }
}

/// صف إعدادات: أيقونة في مربع، عنوان، وصف، وقيمة أو سهم في الآخر.
class SettingsKitTile extends StatelessWidget {
  const SettingsKitTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.onTap,
    this.titleColor,
    this.iconColor,
    this.showChevron = true,
    this.subtitleLtr = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback? onTap;
  final Color? titleColor;
  final Color? iconColor;
  final bool showChevron;

  /// السطر الثاني بيتعرض في اتجاه LTR.
  ///
  /// للسطور اللي أساسها محرف محايد زي «@» قبل اسم لاتيني: جوه جملة عربية
  /// المحرف المحايد بياخد اتجاه الجملة، فالـ«@» كان بيقف في آخر الاسم
  /// («user@» بدل «@user»). عزل بـDirectionality أنضف من Unicode isolates
  /// اللي بتلوّث النسخ وقارئ الشاشة.
  final bool subtitleLtr;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final subtitleText = subtitle;
    return InkWell(
      onTap: onTap,
      child: Container(
        // 48 بسطر واحد و60 بسطرين (س-2).
        constraints: BoxConstraints(
          minHeight: subtitleText == null
              ? _rowMinHeightOneLine
              : _rowMinHeightTwoLine,
        ),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: SettingsType.rowHorizontalPadding,
          vertical: _rowVerticalPadding,
        ),
        child: Row(
          children: <Widget>[
            // أيقونة 24dp عريانة زي واتساب — مش 36 جوه مربع ملوّن.
            Icon(icon, size: Sizes.iconLg, color: iconColor ?? c.textSecondary),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.listTitle.copyWith(
                      fontSize: SettingsType.rowTitleSize,
                      color: titleColor ?? c.textPrimary,
                    ),
                  ),
                  if (subtitleText != null)
                    Directionality(
                      textDirection: subtitleLtr
                          ? TextDirection.ltr
                          : Directionality.of(context),
                      child: Text(
                        subtitleText,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: subtitleLtr ? TextAlign.right : null,
                        style: context.typography.subtitle.copyWith(
                          color: c.textSecondary,
                          height: _subtitleLineHeight,
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (value != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: Space.u8),
                child: Text(
                  value!,
                  style: context.typography.caption.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            if (onTap != null && showChevron)
              // سهم «قدام» من المكتبة: بيتقلب مع الاتجاه في مكان واحد.
              RsChevron(color: c.textDisabled),
          ],
        ),
      ),
    );
  }
}

/// سويتش الإعدادات: ذهبي لما يبقى مفعّل، ورمادي لما يبقى مقفول.
class SettingsKitSwitch extends StatelessWidget {
  const SettingsKitSwitch({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final subtitleText = subtitle;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Container(
          // نفس أرقام الصف العادي: 48 بسطر واحد و60 بسطرين (س-2).
          constraints: BoxConstraints(
            minHeight: subtitleText == null
                ? _rowMinHeightOneLine
                : _rowMinHeightTwoLine,
          ),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: SettingsType.rowHorizontalPadding,
            vertical: _rowVerticalPadding,
          ),
          child: Row(
            children: <Widget>[
              // أيقونة 24dp عريانة زي واتساب — مش 36 جوه مربع ملوّن.
              Icon(icon, size: Sizes.iconLg, color: c.textSecondary),
              const SizedBox(width: Space.u12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle.copyWith(
                        fontSize: SettingsType.rowTitleSize,
                        color: c.textPrimary,
                      ),
                    ),
                    if (subtitleText != null)
                      Text(
                        subtitleText,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.subtitle.copyWith(
                          color: c.textSecondary,
                          height: _subtitleLineHeight,
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.u8),
              // نفس مفتاح واتساب المستخدم في باقي الإعدادات (40×24).
              //
              // مساحة اللمس الافتراضية للمفتاح (48) أكبر من محتوى الصف، فكانت
              // بتخلي صف السويتش 64 مش 48. واتساب بيعمل العكس: صندوق المفتاح
              // بارتفاعه المرسوم، ومساحة اللمس هي الصف كله (InkWell فوقيه).
              Theme(
                data: Theme.of(context).copyWith(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                // ارتفاع ثابت 32 = مسار المفتاح المرسوم. من غيره المفتاح
                // بيحجز 40 (مسار + حشو لمس) وصف السويتش بيطلع 56.
                child: SizedBox(
                  height: Sizes.iconXxl,
                  child: WaSwitch(value: value, onChanged: onChanged),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// صف اختيار واحد من كام اختيار (شيت الاختيار).
class SettingsKitRadio<T> extends StatelessWidget {
  const SettingsKitRadio({
    super.key,
    required this.value,
    required this.groupValue,
    required this.title,
    this.subtitle,
    required this.onSelected,
  });

  final T value;
  final T groupValue;
  final String title;
  final String? subtitle;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selected = value == groupValue;
    final subtitleText = subtitle;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        onTap: () => onSelected(value),
        child: Container(
          constraints: const BoxConstraints(minHeight: _radioMinHeight),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: SettingsType.rowHorizontalPadding,
            vertical: SettingsType.rowVerticalPadding,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: Sizes.iconLg,
                color: selected ? c.accentGold : c.textDisabled,
              ),
              const SizedBox(width: Space.u12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      title,
                      style: context.typography.listTitle.copyWith(
                        color: c.textPrimary,
                      ),
                    ),
                    if (subtitleText != null)
                      Text(
                        subtitleText,
                        style: context.typography.subtitle.copyWith(
                          color: c.textSecondary,
                          height: _subtitleLineHeight,
                          leadingDistribution: TextLeadingDistribution.even,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// هيكل تحميل مكان صف: بلوك رمادي بنفس ارتفاع الصف.
class SettingsKitSkeleton extends StatelessWidget {
  const SettingsKitSkeleton({super.key, this.height = _tileMinHeight});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u16,
        vertical: Space.u8,
      ),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: context.colors.skeletonBase,
          borderRadius: BorderRadius.circular(Radii.r8),
        ),
      ),
    );
  }
}
