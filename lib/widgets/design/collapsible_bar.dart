import 'package:flutter/material.dart';

import '../../design/app_design.dart' show activeMotion;

/// شريط بيفتح ويقفل فوق الكومبوزر (صف ١٣ و١٥ في جدول ٢).
///
/// الظهور: heightFactor من 0 لـ1 مع fade في 200ms. الاختفاء: في 120ms.
/// المحتوى بيفضل موجود أثناء الاختفاء عشان الشريط ينطوي على محتواه بدل ما
/// يختفي في فريم واحد، والقايمة تحته تنط لفوق.
class CollapsibleBar extends StatefulWidget {
  const CollapsibleBar({
    super.key,
    required this.visible,
    required this.child,
  });

  final bool visible;
  final Widget child;

  @override
  State<CollapsibleBar> createState() => _CollapsibleBarState();
}

class _CollapsibleBarState extends State<CollapsibleBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: activeMotion.normal,
    reverseDuration: activeMotion.fast,
  );

  /// آخر محتوى ظاهر: بيتحفظ وقت الفتح عشان الاختفاء يبقى بمحتواه.
  late Widget _content = widget.child;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _controller.value = 1;
  }

  @override
  void didUpdateWidget(CollapsibleBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible) {
      _content = widget.child;
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        // مخفي تمامًا: مفيش ارتفاع ومش بيتقري ولا بيمسك لمس.
        return ExcludeSemantics(
          excluding: !widget.visible,
          child: IgnorePointer(
            ignoring: !widget.visible,
            child: ClipRect(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                heightFactor: t,
                child: Opacity(opacity: t, child: _content),
              ),
            ),
          ),
        );
      },
    );
  }
}
