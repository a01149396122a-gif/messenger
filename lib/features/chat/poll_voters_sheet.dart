import 'package:flutter/material.dart';

import '../../design/app_motion.dart';
import '../../domain/models/poll.dart';
import '../../theme/tokens.dart';
import 'poll_bubble.dart';

/// شيت «شوف الأصوات»: كل خيار بعدد أصواته ومين صوّت له.
///
/// لو الاستطلاع بيخفي الأسماء (`hide_voters`) الأسماء مش بتوصل من السيرفر
/// أصلًا، فالشيت بيعرض الأعداد وسطر واحد يقول إن الأسماء مخفية — بدل ما
/// يعرض قايمة فاضية ويخلّي المستخدم يفتكر إن مفيش حد صوّت.
Future<void> showPollVotersSheet({
  required BuildContext context,
  required Poll poll,
}) {
  return showAppSheet<void>(
    context: context,
    backgroundColor: context.colors.card,
    builder: (_) => _PollVotersSheet(poll: poll),
  );
}

class _PollVotersSheet extends StatelessWidget {
  const _PollVotersSheet({required this.poll});

  final Poll poll;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final List<PollOption> options = poll.sortedOptions;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.u20,
              end: Space.u20,
              top: Space.u20,
              bottom: Space.u4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  poll.question,
                  style: context.typography.listTitle.copyWith(
                    fontSize: TypeSizes.s16,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: Space.u4),
                Text(
                  '${pollVotersLabel(poll.totalVoters)} · ${pollVotesLabel(poll.totalVotes)}',
                  style: context.typography.subtitle.copyWith(
                    color: c.textSecondary,
                  ),
                ),
                if (poll.hideVoters)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(top: Space.u4),
                    child: Text(
                      'أسماء المصوّتين مخفية في الاستطلاع ده',
                      style: context.typography.subtitle.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.u8),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: const EdgeInsetsDirectional.only(
                start: Space.u20,
                end: Space.u20,
                bottom: Space.u24,
              ),
              itemCount: options.length,
              itemBuilder: (BuildContext context, int index) {
                final PollOption option = options[index];
                final bool mine = poll.isMine(option.id);
                return Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: Space.u16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              option.text,
                              style: context.typography.body.copyWith(
                                fontSize: TypeSizes.s15,
                                color: c.textPrimary,
                                fontWeight:
                                    mine ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                          const SizedBox(width: Space.u8),
                          Text(
                            pollVotesLabel(option.votes),
                            style: context.typography.subtitle.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      if (option.voters.isNotEmpty)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            top: Space.u6,
                          ),
                          child: Wrap(
                            spacing: Space.u8,
                            runSpacing: Space.u6,
                            children: <Widget>[
                              for (final PollVoter voter in option.voters)
                                _VoterChip(
                                  name: voter.name.isEmpty ? 'مستخدم' : voter.name,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// اسم مصوّت في كبسولة صغيرة.
class _VoterChip extends StatelessWidget {
  const _VoterChip({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u8,
        vertical: Space.u4,
      ),
      decoration: BoxDecoration(
        color: c.selectedRowBg,
        borderRadius: BorderRadius.circular(Corners.round),
      ),
      child: Text(
        name,
        style: context.typography.subtitle.copyWith(color: c.textPrimary),
      ),
    );
  }
}
