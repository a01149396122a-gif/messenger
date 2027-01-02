import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import 'call_diagnostics.dart';
import '../../theme/tokens.dart';

/// شاشة التشخيص: آخر المكالمات بأرقامها.
///
/// الغرض منها إن المستخدم (وأنا) نعرف من غير تخمين: المكالمة عدّت على سيرفر
/// وسيط ولا اتصال مباشر، وخدت قد إيه للاتصال، وفقد الباكت والتذبذب أد إيه.
class CallDiagnosticsScreen extends StatefulWidget {
  const CallDiagnosticsScreen({super.key});

  @override
  State<CallDiagnosticsScreen> createState() => _CallDiagnosticsScreenState();
}

class _CallDiagnosticsScreenState extends State<CallDiagnosticsScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    CallDiagnosticsStore.instance.load().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تشخيص المكالمات')),
      body: ValueListenableBuilder<List<CallDiagnostics>>(
        valueListenable: CallDiagnosticsStore.instance.entries,
        builder: (context, entries, _) {
          if (_loading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (entries.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'مفيش مكالمات متسجلة لسه. أول مكالمة تخلص هتلاقي أرقامها هنا.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: Space.u8),
            itemBuilder: (context, index) {
              final item = entries[index];
              final when = item.startedAt;
              final theme = Theme.of(context);
              return Card(
                // الكارت ما يقصّش محتواه: سطر التاريخ أول سطر في الكارت،
                // وأي زيادة في ارتفاع الخط كانت بتتقص من فوق.
                clipBehavior: Clip.none,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.u12,
                    Space.u14,
                    Space.u12,
                    Space.u12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        when == null
                            ? 'مكالمة'
                            // \u2066…\u2069 = عزل LTR: التاريخ والوقت ما يتقلبوش
                            // في السطر العربي. الصيغة نفسها من Ar: يوم/شهر
                            // وساعة ٢٤ بأرقام عربية-هندية.
                            : '\u2066${Ar.dayMonth(when)} ${Ar.clock(when)}\u2069',
                        // ارتفاع سطر صريح: من غيره كانت أرقام التاريخ بتطلع
                        // نصّها بره الحد العلوي للكارت ومتقطّعة.
                        strutStyle: const StrutStyle(
                        fontSize: FontSizes.s17,
                          height: 1.6,
                          forceStrutHeight: true,
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(height: 1.6),
                      ),
                      const SizedBox(height: Space.u6),
                      // الحكم في سطر واحد قبل التفاصيل: المسار، ولو فشلت
                      // المكالمة السبب. ده اللي بيتقرا في صورة واحدة.
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          _Chip(
                            text: item.pathLabelAr,
                            tone: item.usedRelay
                                ? _ChipTone.good
                                : _ChipTone.neutral,
                          ),
                          if (item.failed)
                            _Chip(
                              text: item.reasonAr,
                              tone: _ChipTone.bad,
                            ),
                          if (!item.failed && item.endReason.isNotEmpty)
                            _Chip(
                              text: item.reasonAr,
                              tone: _ChipTone.neutral,
                            ),
                        ],
                      ),
                      if (item.failureHintAr.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.u8),
                        Text(
                          item.failureHintAr,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: theme.colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: Space.u8),
                      for (final line in item.linesAr)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.u2),
                          child: Text(line),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

enum _ChipTone { good, bad, neutral }

/// شيب صغير للحكم: لون + نص، من غير أي أرقام.
class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.tone});

  final String text;
  final _ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (Color bg, Color fg) = switch (tone) {
      _ChipTone.good => (
          theme.colorScheme.primary.withValues(alpha: Opacities.a14),
          theme.colorScheme.primary,
        ),
      _ChipTone.bad => (
          theme.colorScheme.error.withValues(alpha: Opacities.a14),
          theme.colorScheme.error,
        ),
      _ChipTone.neutral => (
          theme.colorScheme.onSurface.withValues(alpha: Opacities.a08),
          theme.colorScheme.onSurfaceVariant,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.u10, vertical: Space.u4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(Space.u48),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(color: fg),
      ),
    );
  }
}
