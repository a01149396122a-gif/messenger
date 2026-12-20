import 'package:flutter/material.dart';

import '../../data/app_settings.dart';

/// متبقّي للتوافق: التكبير بقى على مستوى التطبيق كله في [AppTextScale]
/// (design/app_text_scale.dart)، فالشات مش محتاج يلف نفسه لوحده.
class ChatTextScale extends StatelessWidget {
  const ChatTextScale({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: AppSettings.instance.textScale,
        child: child,
        builder: (context, factor, child) {
          // التطبيق كله بيتكبّر من AppTextScale؛ لو الشات اتلف برضه
          // منعملش تكبير تاني.
          if (factor == 1) return child!;
          final device = MediaQuery.of(context);
          return MediaQuery(
            data: device.copyWith(
                textScaler: _ChatTextScaler(device.textScaler, factor)),
            child: child!,
          );
        },
      );
}

class _ChatTextScaler extends TextScaler {
  const _ChatTextScaler(this.base, this.factor);
  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize * factor);

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _ChatTextScaler && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}
