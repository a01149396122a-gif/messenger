import 'package:flutter/material.dart';

import 'call_diagnostics.dart';
import '../../theme/design_tokens.dart';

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
                padding: const EdgeInsets.all(Space.u24),
                child: Text(
                  'مفيش مكالمات متسجلة لسه. أول مكالمة تخلص هتلاقي أرقامها هنا.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(Space.u12),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: Space.u8),
            itemBuilder: (context, index) {
              final item = entries[index];
              final when = item.startedAt;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.u12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        when == null
                            ? 'مكالمة'
                            : '${when.day}/${when.month} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: Space.u6),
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
