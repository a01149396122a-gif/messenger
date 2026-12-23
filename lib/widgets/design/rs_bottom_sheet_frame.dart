import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// إطار السطح السفلي الموحّد: استدارة ٢٤ من فوق ([Radii.sheet])، مقبض
/// ٣٦×٤، خلفية معتمة ([AppPalette.surface]، مش شفافة)، وبيحترم
/// `viewInsets` فالكيبورد ما يغطّيش الحقل.
///
/// المحتوى اللي بيتسكرول لازم يكون هو نفسه `Flexible`/`Expanded`؛ الإطار
/// بيديله أقصى ارتفاع متاح جوه العمود.
class RsBottomSheetFrame extends StatelessWidget {
  const RsBottomSheetFrame({
    super.key,
    required this.child,
    this.title,
    this.showHandle = true,
    this.padding = const EdgeInsetsDirectional.fromSTEB(
      Space.u16,
      Space.u0,
      Space.u16,
      Space.u16,
    ),
  });

  final Widget child;
  final String? title;
  final bool showHandle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = context.p;
    final insets = MediaQuery.viewInsetsOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (showHandle)
                Center(
                  child: Container(
                    width: Sizes.sheetHandleWidth,
                    height: Sizes.sheetHandleHeight,
                    margin: const EdgeInsets.symmetric(vertical: Space.u8),
                    decoration: BoxDecoration(
                      color: palette.divider,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
                ),
              if (title != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16,
                    Space.u4,
                    Space.u16,
                    Space.u12,
                  ),
                  child: Text(
                    title!,
                    style: context.typography.dialogTitle
                        .copyWith(color: palette.textPrimary),
                  ),
                ),
              Flexible(
                child: Padding(padding: padding, child: child),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// فتح الإطار كـmodal bottom sheet بالإعدادات الصح: خلفية شفافة (الإطار
  /// بيرسم لونه بنفسه)، ارتفاع متحرك، وسحب لتحت بيقفل.
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
    bool isScrollControlled = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: context.p.scrim,
      builder: builder,
    );
  }
}
