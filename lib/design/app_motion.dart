import 'package:flutter/cupertino.dart' show CupertinoRouteTransitionMixin;
import 'package:flutter/material.dart';
import 'dart:ui' as ui show SemanticsHitTestBehavior;

import 'app_design.dart' show activeMotion;
import '../theme/design_tokens.dart';

/// كل حركة في التطبيق بتمر من هنا: الانتقال بين الشاشات، الشيت، والحوار.
///
/// الأرقام كلها من توكنز [AppMotion] (مفيش رقم مكتوب هنا)، والقيم بتتقرا من
/// [activeMotion] وقت الإنشاء عشان مفتاح تقليل الحركة يبقى شغّال على المسارات
/// كمان: لما يتقفل، مدة الانتقال بتبقى صفر والمنحنى linear.
///
/// RTL: مسار الصفحة بياخد اتجاهه من [Directionality] المحيط، فالصفحة الجديدة
/// بتزحف من الشمال في العربي ومن اليمين في الإنجليزي من غير أي شرط هنا.

/// صفحة بانتقال واحد لكل التطبيق: زحف من ناحية النهاية + fade.
///
/// الزحف والسحب للرجوع من الحرف جايين من [CupertinoRouteTransitionMixin] في
/// الفريمورك (رخصة BSD-3)، مش مكتوبين بإيدينا: الميكسِن بيوفّر حركة الزحف
/// اللي بتعكس نفسها في RTL، وبيضيف سحب الرجوع من الحرف الرائد مع تحكم كامل
/// في سرعة السحب (الصفحة بتتبع الصباع، مش بتقفز).
class AppPageRoute<T> extends PageRoute<T> with CupertinoRouteTransitionMixin<T> {
  AppPageRoute({
    required this.builder,
    this.maintainState = true,
    super.settings,
    super.fullscreenDialog,
  }) {
    assert(opaque);
  }

  final WidgetBuilder builder;

  @override
  final bool maintainState;

  @override
  String? get title => null;

  @override
  Widget buildContent(BuildContext context) => builder(context);

  /// الدخول 200ms (normal)، والرجوع 120ms (fast) — زي المواصفة.
  @override
  Duration get transitionDuration => activeMotion.normal;

  @override
  Duration get reverseTransitionDuration => activeMotion.fast;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final motion = activeMotion;
    // سحب الرجوع لازم يبقى خطّي مع الصباع: في وسط السحب مفيش fade،
    // الصفحة بتتحرك مع الإصبع وبس.
    if (popGestureInProgress) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: motion.emphasizedCurve,
        reverseCurve: motion.exitCurve,
      ),
      child: super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      ),
    );
  }
}

/// اختصار: [AppPageRoute] من غير ما الشاشة تعرف اسم الكلاس.
Route<T> appPageRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder);

/// شيت سفلي بانتقال التطبيق: يطلع من تحت في 200ms، وينزل بسحب أو ضغط برة
/// في 120ms.
///
/// [scaleFrom] اختياري: قايمة الضغط المطول بتكبر من 0.96 لـ1 وهي طالعة،
/// عشان تبان طالعة من تحت الصباع. باقي الشيتات بتطلع زحف بس.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  bool useSafeArea = false,
  bool showDragHandle = false,
  Color? backgroundColor,
  Color? barrierColor,
  BoxConstraints? constraints,
  double? scaleFrom,
}) {
  final motion = context.motion;
  final navigator = useRootNavigator
      ? Navigator.of(context, rootNavigator: true)
      : Navigator.of(context);
  final controller = BottomSheet.createAnimationController(navigator)
    ..duration = motion.normal
    ..reverseDuration = motion.fast;

  final sheet = showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useRootNavigator: useRootNavigator,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor,
    constraints: constraints,
    transitionAnimationController: controller,
    builder: (sheetContext) {
      final content = builder(sheetContext);
      if (scaleFrom == null) return content;
      return AnimatedBuilder(
        animation: controller,
        builder: (_, child) {
          final t = motion.standardCurve.transform(controller.value);
          return Transform.scale(
            scale: scaleFrom + (1 - scaleFrom) * t,
            alignment: Alignment.bottomCenter,
            child: child,
          );
        },
        child: content,
      );
    },
  );
  // الكنترولر بتاعنا: الـroute مابيملكوش، فلازم يتقفل بعد ما الشيت يخلص.
  return sheet.whenComplete(controller.dispose);
}

/// حوار تأكيد بانتقال التطبيق: تكبير من 0.92 لـ1 مع fade في 200ms، وقفل في
/// 120ms. الحوار بيفضل في نص الشاشة (زي واتساب) — اللي بيتحرك هو ظهوره بس.
///
/// الشكل والسلوك زي `showDialog` بالظبط: نفس الستارة، نفس الإغلاق بالضغط
/// برة، ونفس [SafeArea] حوالين المحتوى.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
  bool useSafeArea = true,
  Color? barrierColor,
  String? barrierLabel,
  RouteSettings? settings,
}) {
  final motion = context.motion;

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel:
        barrierLabel ?? MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: barrierColor ?? const Color(0x8A000000), // design-lint: ok (نفس ستارة showDialog الافتراضية)
    useRootNavigator: useRootNavigator,
    routeSettings: settings,
    transitionDuration: motion.normal,
    pageBuilder: (dialogContext, _, __) {
      Widget dialog = Builder(builder: builder);
      if (useSafeArea) dialog = SafeArea(child: dialog);
      return Semantics(
        hitTestBehavior: ui.SemanticsHitTestBehavior.opaque,
        child: dialog,
      );
    },
    transitionBuilder: (dialogContext, animation, _, child) {
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: motion.emphasizedCurve,
        reverseCurve: motion.exitCurve,
      );
      return FadeTransition(
        opacity: curvedAnimation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.92, end: 1).animate(curvedAnimation),
          child: child,
        ),
      );
    },
  );
}
