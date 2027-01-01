import 'package:flutter/material.dart';

import '../../../data/quick_replies.dart';
import '../../../design/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';

/// شيت «ردود سريعة»: قايمة الردود المحفوظة، ودوسة على واحد بترجّعه
/// (`String?`) عشان الشات يحطه في حقل الكتابة.
///
/// الإدارة جوّه الشيت نفسه: حذف رد من زر، ورد جديد من آخر الشيت — مفيش
/// شاشة تانية المستخدم يدوّر عليها.
Future<String?> showQuickRepliesSheet(BuildContext context) {
  return showAppSheet<String>(
    context: context,
    builder: (BuildContext sheetContext) => const _QuickRepliesSheet(),
  );
}

class _QuickRepliesSheet extends StatelessWidget {
  const _QuickRepliesSheet();

  /// حوار كتابة رد جديد: الاسم مش مطلوب، النص هو اللي بيتحفظ.
  Future<void> _addNew(BuildContext context) async {
    // من غير controller: الحوار بيقفل بحركة، والـcontroller كان بيتشال
    // والـTextField لسه بيرسم (انهيار «used after being disposed»).
    String typed = '';
    final String? text = await showAppDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('رد سريع جديد'),
        content: TextField(
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          maxLength: QuickRepliesStore.maxLength,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(hintText: 'اكتب الرد'),
          onChanged: (String value) => typed = value,
          onSubmitted: (String value) =>
              Navigator.of(dialogContext).pop(value),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(typed),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    await QuickRepliesStore.instance.add(text);
  }

  @override
  Widget build(BuildContext context) {
    final QuickRepliesStore store = QuickRepliesStore.instance;
    return SafeArea(
      child: ValueListenableBuilder<List<String>>(
        valueListenable: store.replies,
        builder: (BuildContext context, List<String> replies, Widget? _) {
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16,
                    Space.u16,
                    Space.u16,
                    Space.u8,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'ردود سريعة',
                      style: context.texts.titleMedium,
                    ),
                  ),
                ),
                if (replies.isEmpty)
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      Space.u16,
                      Space.u8,
                      Space.u16,
                      Space.u8,
                    ),
                    child: Text(
                      'مفيش ردود سريعة لسه. اكتب أول رد من تحت، وبعد كده '
                      'هتلاقيه هنا في أي محادثة.',
                      style: context.texts.bodySmall?.copyWith(
                        color: context.colors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  )
                else
                  for (final String reply in replies)
                    ListTile(
                      title: Text(
                        reply,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'احذف الرد',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => store.remove(reply),
                      ),
                      onTap: () => Navigator.of(context).pop(reply),
                    ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.add_rounded),
                  title: const Text('رد سريع جديد'),
                  onTap: () => _addNew(context),
                ),
                const SizedBox(height: Space.u8),
              ],
            ),
          );
        },
      ),
    );
  }
}
