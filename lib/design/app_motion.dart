import 'dart:ui' as ui show SemanticsHitTestBehavior;

import 'package:flutter/material.dart';

import 'app_design.dart' show activeMotion;
import 'keyboard_inset.dart';
import '../theme/tokens.dart';

/// كل حركة في التطبيق بتمر من هنا: الانتقال بين الشاشات، الشيت، والحوار.
///
/// الأرقام كلها من توكنز [AppMotion] (مفيش رقم مكتوب هنا)، والقيم بتتقرا من
/// [activeMotion] وقت الإنشاء عشان مفتاح تقليل الحركة يبقى شغّال على المسارات
/// كمان: لما يتقفل، مدة الانتقال بتبقى صفر والمنحنى linear.

/// نوع الحركة اللي الصفحة بتدخل بيها — كل نوع من جدول ٣ في المواصفة.
enum AppPageTransition {
  /// زحف خفيف من ناحية النهاية + fade. الافتراضي لكل الشاشات.
  slide,

  /// زحف رأسي خفيف من تحت + fade: محرر الحالة وكروب الأفاتار بس.
  vertical,

  /// تكبير خفيف + fade: عارض الفيديو، شاشة المكالمة، وعارض الحالة.
  scale,

  /// fade لوحده: الشاشة اللي بتستبدل كل حاجة (بوابة التحديث).
  fade,
}

/// إزاحة الزحف الأفقي: 0.12 لكل الشاشات و0.16 للمحادثة (جدول ٣).
const double _kSlideFraction = 0.12;
const double _kChatSlideFraction = 0.16;

/// الزحف الرأسي لشاشات معيّنة.
const double _kVerticalFraction = 0.12;

/// الشفافية اللي الصفحة بتبدأ منها في الزحف (fade من 0.3 لـ1).
const double _kFadeFrom = 0.3;

/// نسبة التكبير اللي الصفحة بتبدأ منها في انتقال scale.
const double _kScaleFrom = 0.96;

/// عرض حرف الشاشة اللي بيمسك سحب الرجوع.
const double _kEdgeWidth = 20;

/// تحت النسبة دي السحب بيتحول لرجوع، فوقها بترتد مكانها.
const double _kPopThreshold = 0.6;

/// صفحة بانتقال واحد لكل التطبيق: زحف + fade في 200ms، ورجوع في 120ms.
///
/// الرقم الصغير في الزحف (0.12 / 0.16) من جدول ٣: الصفحة الجديدة بتزحف
/// شوية مع fade، مش زحف كامل بعرض الشاشة. في العربي بتيجي من الشمال
/// (ناحية end) لأن [Directionality] بتحدد الإشارة.
///
/// سحب الرجوع من الحرف الرائد (اليمين في العربي) شغّال على كل صفحة:
/// الصفحة بتتبع الصباع، وتحت 60% من العرض بتقفل، وفوقها بترتد مكانها.
class AppPageRoute<T> extends PageRoute<T> {
  AppPageRoute({
    required this.builder,
    this.transition = AppPageTransition.slide,
    this.slideFraction = _kSlideFraction,
    this.scaleFrom = _kScaleFrom,
    this.maintainState = true,
    super.settings,
    super.fullscreenDialog,
  }) {
    assert(opaque);
  }

  final WidgetBuilder builder;
  final AppPageTransition transition;
  final double slideFraction;
  final double scaleFrom;

  @override
  final bool maintainState;

  Widget buildContent(BuildContext context) => builder(context);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: buildContent(context),
    );
  }

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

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
    final curved = CurvedAnimation(
      parent: animation,
      curve: motion.emphasizedCurve,
      reverseCurve: motion.exitCurve,
    );
    final fade = FadeTransition(
      opacity: Tween<double>(begin: _kFadeFrom, end: 1).animate(curved),
      child: child,
    );

    final Widget page;
    switch (transition) {
      case AppPageTransition.slide:
        // العربي: الصفحة الجديدة من الشمال (end) — إشارة سالبة.
        final bool rtl = Directionality.of(context) == TextDirection.rtl;
        page = SlideTransition(
          position: Tween<Offset>(
            begin: Offset(rtl ? -slideFraction : slideFraction, 0),
            end: Offset.zero,
          ).animate(curved),
          textDirection: TextDirection.ltr,
          child: fade,
        );
      case AppPageTransition.vertical:
        page = SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, _kVerticalFraction),
            end: Offset.zero,
          ).animate(curved),
          child: fade,
        );
      case AppPageTransition.scale:
        page = FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: scaleFrom, end: 1).animate(curved),
            child: child,
          ),
        );
      case AppPageTransition.fade:
        page = FadeTransition(opacity: curved, child: child);
    }

    // السحب للرجوع على الشاشات اللي بتزحف بس: الشاشات المكبّرة والـfade
    // مش بتزحف، فسحب أفقي عليها مش هيلاقي حاجة يحركها.
    if (transition == AppPageTransition.slide ||
        transition == AppPageTransition.vertical) {
      return _EdgeBackGesture(route: this, child: page);
    }
    return page;
  }
}

/// سحب الرجوع من الحرف الرائد.
///
/// بيقود نفس كنترولر الصفحة، فالصفحة بتتحرك مع الصباع بالظبط، ولو ساب قبل
/// 60% بترتد في 120ms، ولو عدّى بيكمّل رجوع.
class _EdgeBackGesture extends StatefulWidget {
  const _EdgeBackGesture({required this.route, required this.child});

  final PageRoute<dynamic> route;
  final Widget child;

  @override
  State<_EdgeBackGesture> createState() => _EdgeBackGestureState();
}

class _EdgeBackGestureState extends State<_EdgeBackGesture> {
  // ignore: invalid_use_of_protected_member
  AnimationController? get _controller => widget.route.controller;

  bool get _canPop => !widget.route.isFirst && widget.route.navigator != null;

  void _onStart(DragStartDetails details) {
    final controller = _controller;
    if (controller == null || !_canPop) return;
    controller.stop();
  }

  void _onUpdate(DragUpdateDetails details) {
    final controller = _controller;
    if (controller == null || !_canPop) return;
    final width = MediaQuery.sizeOf(context).width;
    if (width <= 0) return;
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    // إشارة "الرجوع": في العربي السحب للشمال (dx سالب) بيرجّع.
    final double back = rtl ? -details.delta.dx : details.delta.dx;
    controller.value = (controller.value - back / width).clamp(0.0, 1.0);
  }

  void _onEnd(DragEndDetails details) {
    final controller = _controller;
    if (controller == null || !_canPop) return;
    final motion = activeMotion;
    if (controller.value < _kPopThreshold) {
      widget.route.navigator!.pop();
    } else {
      controller.animateTo(1, duration: motion.fast, curve: motion.exitCurve);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        widget.child,
        if (_canPop)
          PositionedDirectional(
            start: 0,
            top: 0,
            bottom: 0,
            width: _kEdgeWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: _onStart,
              onHorizontalDragUpdate: _onUpdate,
              onHorizontalDragEnd: _onEnd,
            ),
          ),
      ],
    );
  }
}

/// اختصار: صفحة بزحف 0.12 (كل الشاشات).
AppPageRoute<T> appPageRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder);

/// صفحة المحادثة: زحف 0.16 زي جدول ٣.
AppPageRoute<T> appChatPageRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder, slideFraction: _kChatSlideFraction);

/// صفحة بزحف رأسي من تحت (محرر الحالة وكروب الأفاتار).
AppPageRoute<T> appVerticalPageRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder, transition: AppPageTransition.vertical);

/// صفحة بتكبر من [from] لـ1 مع fade (المكالمة، عارض الفيديو، عارض الحالة).
AppPageRoute<T> appScalePageRoute<T>(
  WidgetBuilder builder, {
  double from = _kScaleFrom,
}) =>
    AppPageRoute<T>(
      builder: builder,
      transition: AppPageTransition.scale,
      scaleFrom: from,
    );

/// صفحة بـfade لوحده (الشاشة اللي بتستبدل كل حاجة).
AppPageRoute<T> appFadePageRoute<T>(WidgetBuilder builder) =>
    AppPageRoute<T>(builder: builder, transition: AppPageTransition.fade);

/// شيت سفلي بانتقال التطبيق: يطلع من تحت في 200ms، وينزل بسحب أو ضغط برة
/// في 120ms.
///
/// [scaleFrom] اختياري: قايمة الضغط المطول بتكبر من 0.96 لـ1 وهي طالعة،
/// عشان تبان طالعة من تحت الصباع. باقي الشيتات بتطلع زحف بس.
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = false,
  bool useSafeArea = false,
  bool showDragHandle = false,
  Color? backgroundColor,
  Color? barrierColor,
  BoxConstraints? constraints,
  double? scaleFrom,
  /// منحنى الطلوع. الافتراضي [AppMotion.decelerateCurve] (جدول ٢ صف ١)؛
  /// الشيتات اللي بتظهر نتيجة إجراء مباشر (زي «إضافة شخص») بتاخد
  /// [AppMotion.enterCurve].
  Curve? enterCurve,
  /// محتوى الشيت بيتلف في تمرير لو أطول من الشاشة — الافتراضي.
  ///
  /// من غيره الشيت الطويل بيتقطع من تحت ومفيش طريقة توصل لآخر بند، وأي شيت
  /// جديد بيتكتب النهارده بيتكرر فيه نفس الغلط. الاستثناء الوحيد: الشيت اللي
  /// جوّاه قايمة بتسكرول لوحدها (`ListView`/`SingleChildScrollView` رأسية)
  /// بيمرّر `scrollBody: false` عشان ما يحصلش تمرير جوه تمرير.
  bool scrollBody = true,
}) {
  final motion = context.motion;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    useRootNavigator: useRootNavigator,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    backgroundColor: backgroundColor,
    barrierColor: barrierColor,
    // سقف الارتفاع: ٩٠٪ من الشاشة. من غيره الشيت الطويل بيتقطع من تحت
    // ومفيش طريقة توصل لآخر عنصر فيه.
    constraints: constraints ??
        BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
    // المدد والمنحنيات من التوكنز: 200ms طلوع، 120ms نزول.
    sheetAnimationStyle: AnimationStyle(
      duration: motion.normal,
      reverseDuration: motion.fast,
      // جدول ٢ صف ١: fastOutSlowIn للطلوع (أو المنحنى المطلوب)،
      // وexitCurve للنزول.
      curve: enterCurve ?? motion.decelerateCurve,
      reverseCurve: motion.exitCurve,
    ),
    builder: (sheetContext) => ValueListenableBuilder<double>(
          // قياس كيبورد الويب مش جاي من MediaQuery، فلازم نعيد بناء الشيت
          // لما الرقم يتغيّر.
          valueListenable: KeyboardInset.value,
          builder: (BuildContext sheetContext, double _, Widget? __) {
      // الكيبورد: `isScrollControlled: true` معناها إن الشيت **مش** بيتزحزح
      // لوحده لما الكيبورد يفتح — Flutter بيسيب المساحة دي على اللي فاتح
      // الشيت. من غير السطر ده، الشيت بيفضل في مكانه والكيبورد بيغطيه،
      // والحقل اللي عليه التركيز بس هو اللي بيفضل باين فوق الكيبورد من غير
      // كونتينر (ده اللي بيحصل في «إضافة شخص»). المسافة دي بتتحسب هنا
      // مرة واحدة لكل الشيتات بدل ما كل شيت يحسبها لوحده.
      // على الأصلي الرقم جاي من Flutter، وعلى الويب من قياس الـvisualViewport
      // ([KeyboardInset])، والأكبر فيهم هو اللي يهمنا.
      final double keyboard = MediaQuery.viewInsetsOf(sheetContext).bottom >
              KeyboardInset.value.value
          ? MediaQuery.viewInsetsOf(sheetContext).bottom
          : KeyboardInset.value.value;
      Widget content = builder(sheetContext);
      if (keyboard > 0) {
        content = Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          // والسقف بينقص بمقدار الكيبورد: من غيره الشيت اللي واصل ٩٠٪ من
          // الشاشة بيطلع فوق الشاشة من فوق لما الكيبورد يفتح.
          //
          // وبيتقصّ من تحت عند [Space.u120]: كيبورد أكبر من ٩٠٪ من الشاشة
          // (شاشة قصيرة + كيبورد كبير + مقياس خط) كان بيطلّع سقف سالب،
          // و`BoxConstraints` بترفض القيمة دي في وضع الـdebug.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (MediaQuery.sizeOf(sheetContext).height * 0.9 -
                      keyboard)
                  .clamp(Space.u120, double.infinity),
            ),
            child: content,
          ),
        );
      }
      if (scrollBody) {
        // تمرير داخلي للشيتات اللي محتواها عمود طويل (قوايم خيارات، شيتات
        // إعدادات). من غيره آخر عنصر بيتقطع ومفيش طريقة توصله.
        content = SingleChildScrollView(
          // مسافة سفلية آمنة: آخر بند ما يلزقش في حرف الشاشة على الأجهزة
          // اللي فيها شريط إيماءات.
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(sheetContext).bottom + Space.u16,
          ),
          child: content,
        );
      }
      if (scaleFrom == null) return content;
      // قايمة الضغط المطول بتكبر وهي طالعة: تبان طالعة من تحت الصباع.
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: scaleFrom, end: 1),
        duration: motion.normal,
        curve: motion.standardCurve,
        builder: (_, scale, child) => Transform.scale(
          scale: scale,
          alignment: Alignment.bottomCenter,
          child: child,
        ),
        child: content,
      );
          },
        ),
  );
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
    barrierLabel: barrierLabel ??
        MaterialLocalizations.of(context).modalBarrierDismissLabel,
    // design-lint: ok (نفس ستارة showDialog الافتراضية)
    barrierColor: barrierColor ?? const Color(0x8A000000),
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
