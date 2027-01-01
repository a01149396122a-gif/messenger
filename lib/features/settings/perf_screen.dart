import 'package:flutter/material.dart';

import '../../data/perf_log.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// «أداء»: آخر ١٠ قياسات مخزّنة على الجهاز، نص بسيط من غير أي رسوم.
///
/// الشاشة دي بتظهر بس في بيلد القياس (`--dart-define=PERF_TRACE=true`).
/// الهدف: المستخدم يفتح شوية شاتات، يدخل هنا، يقرا الأرقام ويصوّرها —
/// من غير كابل ولا logcat.
class PerfScreen extends StatefulWidget {
  const PerfScreen({super.key});

  @override
  State<PerfScreen> createState() => _PerfScreenState();
}

class _PerfScreenState extends State<PerfScreen> {
  Future<List<Map<String, dynamic>>>? _items;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final Future<List<Map<String, dynamic>>> items = PerfLog.all();
    setState(() {
      _items = items;
    });
  }

  /// سطر واحد لكل قياس: الاسم — الرقم — الوقت.
  String _line(Map<String, dynamic> item) {
    final Object? name = item['name'];
    final Object? ms = item['ms'];
    final Object? at = item['at'];
    String time = '';
    if (at is String && at.length >= 19) {
      // ISO: 2026-12-25T19:07:22.123 → 19:07:22
      time = at.substring(11, 19);
    }
    return '$name — $ms ms — $time';
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: SettingsAppBar(
          'أداء',
          divider: true,
          actions: <Widget>[
            IconButton(
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
            ),
          ],
        ),
        body: DesktopSettingsBody(
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _items,
            builder: (
              BuildContext context,
              AsyncSnapshot<List<Map<String, dynamic>>> snap,
            ) {
              final List<Map<String, dynamic>> all =
                  snap.data ?? <Map<String, dynamic>>[];
              final List<Map<String, dynamic>> last =
                  all.length > 10 ? all.sublist(0, 10) : all;
              if (all.isEmpty) {
                return Center(
                  child: Text(
                    'مفيش قياسات لسه — افتح كام محادثة وارجع هنا',
                    style: context.texts.bodyMedium,
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u16,
                  vertical: Space.u12,
                ),
                children: <Widget>[
                  const SettingsSectionLabel('آخر القياسات'),
                  SettingsCard(
                    children: <Widget>[
                      for (final Map<String, dynamic> item in last)
                        Padding(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: Space.u16,
                            vertical: Space.u12,
                          ),
                          child: Text(
                            _line(item),
                            style: context.texts.bodyMedium,
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
