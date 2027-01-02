import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';

import '../../data/local_message_store.dart';
import '../../theme/tokens.dart';
import 'settings_widgets.dart';

/// صف تشخيصي في الإعدادات: عدّاد الحفظ وأسباب فشله وحجم مفاتيح الكاش.
///
/// **وضع التطوير بس.** الغرض منه سؤال واحد: لما الكاش ما يتكتبش، هل
/// `save` مااتنداش أصلًا، ولا اتندى ورفض نفسه — ومين اللي نداه.
///
/// في release الويدجت **مش بيتبني خالص**: `kReleaseMode` ثابت وقت الترجمة،
/// فالقسم مش بيتضاف والشجرة مش بتشيله.
class CacheDiagnosticsTile extends StatelessWidget {
  const CacheDiagnosticsTile({super.key});

  @override
  Widget build(BuildContext context) {
    if (kReleaseMode) return const SizedBox.shrink();
    return SettingsTile(
      icon: Icons.monitor_heart_outlined,
      title: 'تشخيص الكاش (تطوير)',
      subtitle: 'عدّاد الحفظ وأسباب فشله',
      onTap: () => _show(context),
    );
  }

  Future<void> _show(BuildContext context) async {
    final String report = await LocalMessageStore.debugReport();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تشخيص الكاش'),
        content: SingleChildScrollView(
          child: SelectableText(
            report,
              style: const TextStyle(fontSize: FontSizes.s13, height: 1.5),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }
}
