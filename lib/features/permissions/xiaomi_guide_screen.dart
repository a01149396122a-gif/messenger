import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';

/// توجيه قصير لمستخدمي شاومي (MIUI/HyperOS).
///
/// النظام بيمنع التطبيقات من الشغل في الخلفية بطريقتين: التشغيل التلقائي
/// (Autostart) وتحسين البطارية. من غيرهم الإشعارات بتتأخر أو مش بتوصل
/// خالص، وده مش عيب في التطبيق — ده إعداد نظام لازم المستخدم يفعّله.
class XiaomiGuideScreen extends StatefulWidget {
  const XiaomiGuideScreen({super.key, this.service});

  final PermissionService? service;

  @override
  State<XiaomiGuideScreen> createState() => _XiaomiGuideScreenState();
}

class _XiaomiGuideScreenState extends State<XiaomiGuideScreen> {
  PermissionService get _service =>
      widget.service ?? PermissionService.instance;

  bool _ignoringBattery = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final ignoring = await _service.isIgnoringBatteryOptimizations();
    if (!mounted) return;
    setState(() => _ignoringBattery = ignoring);
  }

  Future<void> _openAutostart() async {
    if (_busy) return;
    setState(() => _busy = true);
    final opened = await _service.openAutostartSettings();
    if (!mounted) return;
    setState(() => _busy = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'جهازك مش فاتح الشاشة دي لوحده. افتحها من: الإعدادات ← التطبيقات '
            '← رسايل ← التشغيل التلقائي.',
          ),
        ),
      );
    }
  }

  Future<void> _askBattery() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _service.requestIgnoreBatteryOptimizations();
    await _refresh();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Future<void> _openDetails() async {
    final uri = Uri.parse('https://dontkillmyapp.com/xiaomi');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('افتح اللينك ده من المتصفح: $uri')),
      );
    }
  }

  Future<void> _done() async {
    await _service.markXiaomiGuideSeen();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('عشان الإشعارات توصل على شاومي')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            Text(
              'شاومي بتوقف التطبيقات في الخلفية عشان البطارية، وساعتها '
              'الرسايل بتتأخر. الخطوتين دول بيخلّوا التطبيق يفضل صاحي:',
              style: context.typography.body,
            ),
            const SizedBox(height: 20),
            _StepCard(
              number: '١',
              title: 'فعّل التشغيل التلقائي (Autostart)',
              detail: 'من غيرها النظام بيمنع التطبيق يشتغل من نفسه بعد '
                  'ما تقفل الشاشة.',
              action: OutlinedButton.icon(
                onPressed: _busy ? null : _openAutostart,
                icon: const Icon(Icons.power_settings_new, size: 18),
                label: const Text('افتح إعدادات Autostart'),
              ),
            ),
            const SizedBox(height: 12),
            _StepCard(
              number: '٢',
              title: 'اسمح بالعمل في الخلفية',
              detail: _ignoringBattery
                  ? 'متظبّطة خلاص — التطبيق مستثنى من تحسين البطارية.'
                  : 'استثناء التطبيق من تحسين البطارية بيخليه ما يتقفلش '
                      'وانت مش بتستخدمه.',
              action: OutlinedButton.icon(
                onPressed: _busy ? null : _askBattery,
                icon: Icon(
                  _ignoringBattery ? Icons.check_circle : Icons.battery_saver,
                  size: 18,
                ),
                label: Text(_ignoringBattery ? 'متظبّطة' : 'اسمح'),
              ),
            ),
            const SizedBox(height: 20),
            TextButton(
              onPressed: _openDetails,
              child: const Text(
                  'لو الأزرار مش ظاهرة على جهازك — الخطوات بالتفصيل'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _done,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.detail,
    required this.action,
  });

  final String number;
  final String title;
  final String detail;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: context.colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.radii.lg),
        side: BorderSide(color: context.colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 14,
                  backgroundColor:
                      context.colors.primary.withValues(alpha: 0.14),
                  child: Text(
                    number,
                    style: TextStyle(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15, // design-lint: ok
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(detail, style: context.typography.meta),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft, child: action),
          ],
        ),
      ),
    );
  }
}
