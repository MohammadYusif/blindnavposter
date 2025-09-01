import 'package:flutter/material.dart';

class AdvancedSettingsResult {
  final int topK;
  final double conf;
  final int intervalMs;
  final int cooldownSec;
  final int repeatSec;
  final String activeStyle; // short | medium | long

  AdvancedSettingsResult({
    required this.topK,
    required this.conf,
    required this.intervalMs,
    required this.cooldownSec,
    required this.repeatSec,
    required this.activeStyle,
  });

  @override
  String toString() =>
      'AdvancedSettingsResult(topK=$topK, conf=$conf, intervalMs=$intervalMs, '
      'cooldownSec=$cooldownSec, repeatSec=$repeatSec, activeStyle=$activeStyle)';
}

class AdvancedSettingsPage extends StatefulWidget {
  const AdvancedSettingsPage({
    super.key,
    required this.topK,
    required this.conf,
    required this.intervalMs,
    required this.cooldownSec,
    required this.repeatSec,
    required this.activeStyle,
    required this.isArabic,
  });

  final int topK;
  final double conf;
  final int intervalMs;
  final int cooldownSec;
  final int repeatSec;
  final String activeStyle;
  final bool isArabic;

  @override
  State<AdvancedSettingsPage> createState() => _AdvancedSettingsPageState();
}

class _AdvancedSettingsPageState extends State<AdvancedSettingsPage> {
  // defaults
  static const _DEF_TOPK = 3;
  static const _DEF_CONF = 0.30;
  static const _DEF_INTERVAL = 700;
  static const _DEF_COOLDOWN = 3;
  static const _DEF_REPEAT = 8;
  static const _DEF_STYLE = 'short';

  late int _topK;
  late double _conf;
  late int _intervalMs;
  late int _cooldownSec;
  late int _repeatSec;
  late String _activeStyle;

  String _t(String en, String ar) => widget.isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _topK = widget.topK;
    _conf = widget.conf;
    _intervalMs = widget.intervalMs;
    _cooldownSec = widget.cooldownSec;
    _repeatSec = widget.repeatSec;
    _activeStyle = widget.activeStyle;
  }

  void _resetToDefaults({bool showSnack = true}) {
    setState(() {
      _topK = _DEF_TOPK;
      _conf = _DEF_CONF;
      _intervalMs = _DEF_INTERVAL;
      _cooldownSec = _DEF_COOLDOWN;
      _repeatSec = _DEF_REPEAT;
      _activeStyle = _DEF_STYLE;
    });
    if (showSnack) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_t('Advanced settings reset to defaults.',
                            'تمت إعادة الإعدادات المتقدّمة للوضع الافتراضي.')),
          duration: const Duration(milliseconds: 900),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('Advanced Settings', 'إعدادات متقدّمة')),
        actions: [
          TextButton(
            onPressed: _resetToDefaults,
            child: Text(
              _t('Reset', 'إعادة ضبط'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
          TextButton(
            onPressed: _saveAndPop,
            child: Text(
              _t('Save', 'حفظ'),
              style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _section(
            icon: Icons.hearing_rounded,
            title: _t('Passive speech', 'النطق (الوضع السلبي)'),
            children: [
              _sliderTile(
                title: '${_t("Top-K (items)", "أقرب عناصر")} : $_topK',
                value: _topK.toDouble(),
                min: 1, max: 3, divisions: 2,
                onChanged: (v) => setState(() => _topK = v.round()),
                capEn: 'How many nearest objects to mention.',
                capAr: 'كم عنصر يذكره في الجملة.',
              ),
              _sliderTile(
                title: '${_t("Confidence (conf)", "حساسية الكشف")} : ${_conf.toStringAsFixed(2)}',
                value: _conf,
                min: 0.25, max: 0.55, divisions: 30,
                onChanged: (v) => setState(() => _conf = v),
                capEn: 'Higher = fewer false alerts, may miss small/far objects.',
                capAr: 'الأعلى يقلل الضوضاء لكنه قد يفوّت أشياء صغيرة/بعيدة.',
              ),
              _sliderTile(
                title: '${_t("Capture interval (ms)", "فاصل الالتقاط (ملّي)")} : $_intervalMs',
                value: _intervalMs.toDouble(),
                min: 500, max: 1000, divisions: 10,
                onChanged: (v) => setState(() => _intervalMs = (v~/50)*50),
                capEn: 'How often to grab a frame in passive mode.',
                capAr: 'كل كم ملّي ثانية نلقط إطار في الوضع السلبي.',
              ),
              _sliderTile(
                title: '${_t("Cooldown (sec)", "مهلة بين الجمل (ث)")} : $_cooldownSec',
                value: _cooldownSec.toDouble(),
                min: 2, max: 6, divisions: 4,
                onChanged: (v) => setState(() => _cooldownSec = v.round()),
                capEn: 'Minimum delay before speaking again.',
                capAr: 'أقل مهلة قبل النطق مرة ثانية.',
              ),
              _sliderTile(
                title: '${_t("Repeat same after (sec)", "إعادة نفس الجملة بعد (ث)")} : $_repeatSec',
                value: _repeatSec.toDouble(),
                min: 8, max: 20, divisions: 12,
                onChanged: (v) => setState(() => _repeatSec = v.round()),
                capEn: 'Repeat the same sentence after this time if unchanged.',
                capAr: 'يعيد نفس الجملة بعد هذه المدة إذا ما تغيّر شيء.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          _section(
            icon: Icons.chat_bubble_outline_rounded,
            title: _t('Active response', 'رد الوصف (Active)'),
            children: [
              Text(
                _t('Response length:', 'طول الرد:'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(_t('Short', 'قصير')),
                    selected: _activeStyle == 'short',
                    onSelected: (_) => setState(() => _activeStyle = 'short'),
                  ),
                  ChoiceChip(
                    label: Text(_t('Medium', 'متوسط')),
                    selected: _activeStyle == 'medium',
                    onSelected: (_) => setState(() => _activeStyle = 'medium'),
                  ),
                  ChoiceChip(
                    label: Text(_t('Long', 'طويل')),
                    selected: _activeStyle == 'long',
                    onSelected: (_) => setState(() => _activeStyle = 'long'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _t(
                  'Short ≈7–9 words • Medium ≤15 words • Long = 1–2 sentences.',
                  'قصير ≈ 7–9 كلمات • متوسط ≤ 15 كلمة • طويل = جملة أو جملتين.',
                ),
                style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.25),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Bottom actions: Save & Reset
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saveAndPop,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(_t('Save & Apply', 'حفظ وتطبيق')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _resetToDefaults(),
                  icon: const Icon(Icons.settings_backup_restore_rounded),
                  label: Text(_t('Reset', 'إعادة ضبط')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _saveAndPop() {
    Navigator.pop(
      context,
      AdvancedSettingsResult(
        topK: _topK,
        conf: _conf,
        intervalMs: _intervalMs,
        cooldownSec: _cooldownSec,
        repeatSec: _repeatSec,
        activeStyle: _activeStyle,
      ),
    );
  }

  Widget _section({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface.withOpacity(.15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: cs.primary),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _sliderTile({
    required String title,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
    required String capEn,
    required String capAr,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        Slider(
          value: value, min: min, max: max, divisions: divisions,
          onChanged: onChanged,
        ),
        Text(
          widget.isArabic ? capAr : capEn,
          style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.25),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}