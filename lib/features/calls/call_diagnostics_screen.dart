import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import 'call_diagnostics.dart';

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
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = entries[index];
              final when = item.startedAt;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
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
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      for (final line in item.linesAr)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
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
