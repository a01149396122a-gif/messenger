import 'dart:async';
import 'dart:ui' show PointerDeviceKind, SemanticsRole;

import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// قائمة منسدلة زي `showMenu` بس **بخلفية معتمة** ورا القائمة.
///
/// `showMenu` بتاعة Material بتفتح القائمة على خلفية شفافة (`barrierColor`
/// بترجّع `null`)، فالنص اللي ورا القائمة (عنوان الشاشة، شريط البحث، شرائح
/// الفلترة) بيتقري مع بنود القائمة وكأنهم فوق بعض. الدالة دي بتفتح نفس
/// البنود بنفس الشكل (`PopupMenuItem` / `PopupMenuDivider` جوه
/// `Material` بنفس المقاس والارتفاع والظل)، بس على راوت فيها سكریم بيقفل
/// باللمس بره القائمة أو بزر الرجوع.
Future<T?> showAppMenu<T>({
  required BuildContext context,
  required Rect anchor,
  required List<PopupMenuEntry<T>> items,
  Color? color,
  Color scrimColor = const Color(0x66000000),
  double? elevation,
  ShapeBorder? shape,
  BoxConstraints? constraints,
  String semanticLabel = 'قائمة',
}) {
  return Navigator.of(context, rootNavigator: false).push<T>(
    _AppMenuRoute<T>(
      anchor: anchor,
      items: items,
      color: color,
      scrimColor: scrimColor,
      elevation: elevation,
      shape: shape,
      constraints: constraints,
      semanticLabel: semanticLabel,
    ),
  );
}

/// نفس حدود قائمة Material: أضيق عرض ١١٢، أوسع عرض ٢٨٠، والخطوة ٥٦.
const double _kMenuMinWidth = 112;
const double _kMenuMaxWidth = 5.0 * 56.0;
const double _kMenuWidthStep = 56;
const double _kMenuScreenPadding = 8.0;

class _AppMenuRoute<T> extends PopupRoute<T> {
  _AppMenuRoute({
    required this.anchor,
    required this.items,
    required this.color,
    required this.scrimColor,
    required this.elevation,
    required this.shape,
    required this.constraints,
    required this.semanticLabel,
  });

  /// مستطيل الزر اللي القائمة بتتفتح تحته (إحداثيات الشاشة).
  final Rect anchor;
  final List<PopupMenuEntry<T>> items;
  final Color? color;
  final Color scrimColor;
  final double? elevation;
  final ShapeBorder? shape;
  final BoxConstraints? constraints;
  final String semanticLabel;

  @override
  Color? get barrierColor => scrimColor;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => semanticLabel;

  /// نفس مدة قائمة Material تقريبًا: بتفتح بسرعة ومش بتعمل أنيميشن مبالغ.
  @override
  Duration get transitionDuration => const Duration(milliseconds: 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final TextDirection textDirection = Directionality.of(context);
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return CustomSingleChildLayout(
      delegate: _AppMenuLayout(
        anchor: anchor,
        textDirection: textDirection,
        padding: safe,
      ),
      child: FadeTransition(
        opacity: animation,
        child: Material(
          type: MaterialType.card,
          color: color,
          elevation: elevation ?? 0,
          shape: shape ??
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.r8),
              ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: constraints ??
                const BoxConstraints(
                  minWidth: _kMenuMinWidth,
                  maxWidth: _kMenuMaxWidth,
                ),
            child: IntrinsicWidth(
              stepWidth: _kMenuWidthStep,
              child: Semantics(
                role: SemanticsRole.menu,
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: semanticLabel,
                // القائمة بتتسحب بالماوس كمان مش باللمس بس: على الويب
                // `SingleChildScrollView` بتتجاهل سحب الماوس افتراضيًا،
                // فقائمة المحادثة (١٣ بند) كانت آخر بند فيها («انسخ رابط
                // المحادثة») مقصوص ومفيش طريق توصله بالماوس — عجلة
                // الماوس بس، ومحدش بيجرّبها على قائمة منسدلة.
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: <PointerDeviceKind>{
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                      PointerDeviceKind.stylus,
                    },
                  ),
                  child: SingleChildScrollView(
                    child: ListBody(children: items),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// مكان القائمة: تحت الزر، متحاذية على حافة الزر في اتجاه القراءة، ومحشورة
/// جوه الشاشة (٨px من كل ناحية) زي قائمة Material بالظبط.
class _AppMenuLayout extends SingleChildLayoutDelegate {
  _AppMenuLayout({
    required this.anchor,
    required this.textDirection,
    required this.padding,
  });

  final Rect anchor;
  final TextDirection textDirection;
  final EdgeInsets padding;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(constraints.biggest).deflate(
      const EdgeInsets.all(_kMenuScreenPadding) + padding,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final double wantedX = textDirection == TextDirection.rtl
        ? anchor.right - childSize.width
        : anchor.left;
    double x = wantedX;
    double y = anchor.bottom;

    if (x < _kMenuScreenPadding + padding.left) {
      x = _kMenuScreenPadding + padding.left;
    } else if (x + childSize.width >
        size.width - _kMenuScreenPadding - padding.right) {
      x = size.width - childSize.width - _kMenuScreenPadding - padding.right;
    }
    if (y < _kMenuScreenPadding + padding.top) {
      y = _kMenuScreenPadding + padding.top;
    } else if (y + childSize.height >
        size.height - _kMenuScreenPadding - padding.bottom) {
      y = size.height - childSize.height - _kMenuScreenPadding - padding.bottom;
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_AppMenuLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      textDirection != oldDelegate.textDirection ||
      padding != oldDelegate.padding;
}

/// زرار «⋮» بيفتح [showAppMenu] تحت نفسه — بديل `PopupMenuButton` في
/// الأماكن اللي القايمة كانت بتتراكب مع النص اللي وراها.
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.icon,
    required this.itemBuilder,
    required this.onSelected,
    this.color,
    this.tooltip,
    this.offset = const Offset(0, Space.u4),
    this.shape,
    this.elevation,
    this.menuColor,
  });

  final IconData icon;
  final List<PopupMenuEntry<T>> Function(BuildContext context) itemBuilder;
  final ValueChanged<T> onSelected;
  final Color? color;
  final String? tooltip;

  /// المسافة بين حرف الزرار وبداية القائمة.
  final Offset offset;
  final ShapeBorder? shape;
  final double? elevation;

  /// لون خلفية القائمة (زي `PopupMenuButton.color`).
  final Color? menuColor;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (BuildContext buttonContext) => IconButton(
        icon: Icon(icon, color: color),
        tooltip: tooltip,
        onPressed: () => unawaited(_open(buttonContext)),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Size size = box != null && box.hasSize
        ? box.size
        : const Size(Sizes.touchTargetMin, Sizes.touchTargetMin);
    final Offset origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final T? value = await showAppMenu<T>(
      context: context,
      anchor: Rect.fromLTWH(
        origin.dx + offset.dx,
        origin.dy + size.height + offset.dy - 1,
        size.width,
        1,
      ),
      items: itemBuilder(context),
      shape: shape,
      elevation: elevation,
      color: menuColor,
    );
    if (value != null) onSelected(value);
  }
}
