import 'package:flutter/material.dart';

import '../../data/chat_lists_prefs.dart';
import '../../theme/app_theme.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';

/// القوائم: أي شرائح تظهر فوق قايمة المحادثات وبأي ترتيب.
///
/// «الكل» ثابتة أول شريحة ومش بتتشال — من غيرها القايمة مالهاش معنى.
/// الباقي (غير مقروءة / المجموعات) بيتحكموا من هنا، و`ChatListScreen`
/// بيبني الشرائح من نفس المصدر، فالتغيير بيبان في القايمة على طول.
class ListsSettingsScreen extends StatelessWidget {
  const ListsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ChatListsPrefs prefs = ChatListsPrefs.instance;
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('القوائم', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ValueListenableBuilder<List<ChatListChip>>(
              valueListenable: prefs.chips,
              builder: (BuildContext context, List<ChatListChip> visible, _) {
                return ListView(
                  padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
                  children: <Widget>[
                    const SettingsKitLabel('شرائح قايمة المحادثات'),
                    SettingsKitCard(
                      children: <Widget>[
                        // «الكل»: ظاهرة دايمًا، والسويتش مقفول ومش بيتحرك.
                        const SettingsKitSwitch(
                          icon: Icons.forum_outlined,
                          title: 'الكل',
                          subtitle: 'ثابتة — أول شريحة ومش بتتشال',
                          value: true,
                          onChanged: null,
                        ),
                        for (final ChatListChip chip in ChatListChip.values)
                          SettingsKitSwitch(
                            icon: chip == ChatListChip.unread
                                ? Icons.mark_chat_unread_outlined
                                : Icons.groups_outlined,
                            title: chip.label,
                            subtitle: visible.contains(chip)
                                ? 'ظاهرة في القايمة'
                                : 'مخفية من القايمة',
                            value: visible.contains(chip),
                            onChanged: (bool next) =>
                                prefs.setVisible(chip, next),
                          ),
                      ],
                    ),
                    if (visible.length > 1) ...<Widget>[
                      const SettingsKitLabel('الترتيب'),
                      SettingsKitCard(
                        children: <Widget>[
                          for (int i = 0; i < visible.length; i++)
                            _OrderRow(
                              chip: visible[i],
                              index: i,
                              count: visible.length,
                            ),
                        ],
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        Space.u24,
                        Space.u16,
                        Space.u24,
                        0,
                      ),
                      child: Text(
                        'الشرائح المقفولة بتختفي من فوق القايمة، والترتيب هنا هو '
                        'ترتيبها هناك. سيب مفتوح اللي بتستخدمه بس.',
                        style: context.texts.bodySmall?.copyWith(
                          color: context.colors.textSecondary,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// صف ترتيب: اسم الشريحة وسهمين لفوق وتحت.
class _OrderRow extends StatelessWidget {
  const _OrderRow({
    required this.chip,
    required this.index,
    required this.count,
  });

  final ChatListChip chip;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ChatListsPrefs prefs = ChatListsPrefs.instance;
    return Container(
      constraints: const BoxConstraints(minHeight: Space.u48),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: SettingsType.rowHorizontalPadding,
      ),
      child: Row(
        children: <Widget>[
          Text('${index + 1}.', style: context.texts.bodySmall),
          const SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              chip.label,
              style: context.typography.listTitle
                  .copyWith(color: context.colors.textPrimary),
            ),
          ),
          IconButton(
            tooltip: 'اطلع فوق',
            onPressed: index == 0 ? null : () => prefs.move(chip, -1),
            icon: const Icon(Icons.keyboard_arrow_up_rounded),
          ),
          IconButton(
            tooltip: 'انزل تحت',
            onPressed: index == count - 1 ? null : () => prefs.move(chip, 1),
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
        ],
      ),
    );
  }
}
