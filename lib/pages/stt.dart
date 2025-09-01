import 'package:flutter/foundation.dart' show debugPrint;
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// أوامر عليا نستنتجها من الكلام
enum VoiceCommand { active, passive, stop, none }

// بدّلها إلى true لو حاب تشغّل طباعات هذا الملف
const bool kSttDebug = false;

class SttService {
  SttService._();
  static final SttService i = SttService._();

  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _inited = false;
  bool _available = false;
  bool _listening = false;
  String _localeId = 'en-US';

  bool get isListening => _listening;
  bool get isAvailable => _available;
  String get localeId => _localeId;

  static const List<String> _ACTIVE_EN = [
    "active","activate","let's go","lets go","begin","start","go","describe"
  ];
  static const List<String> _PASSIVE_EN = ["passive","resume","alerts","continue"];
  static const List<String> _STOP_EN    = [
    "stop","mute","cancel","enough","stop it","cancel it","be quiet","shut up"
  ];

  static const List<String> _ACTIVE_AR = [
    "نشط","يلا","ابدأ","ابدا","وصف","اوصف","ابدأ الوصف","ابدأ وصف","صف"
  ];
  static const List<String> _PASSIVE_AR = ["سلبي","تنبيهات","استمر","تابع"];
  static const List<String> _STOP_AR    = [
    "قف","توقف","وقف","كفاية","اسكت","اصمت","صامت","اسكتي","اسكتوا","اهدأ"
  ];

  static final RegExp _arabicMarks = RegExp(r'[\u064B-\u0652\u0670\u0640]');
  static String _normalize(String s) =>
      s.toLowerCase().replaceAll(_arabicMarks, '');

  VoiceCommand classifyCommand(String raw) {
    final t = _normalize(raw.trim());
    bool _has(List<String> keys) => keys.any((k) => t.contains(_normalize(k)));
    if (_has(_ACTIVE_EN) || _has(_ACTIVE_AR)) { if (kSttDebug) debugPrint('[CMD] ACTIVE "$raw"'); return VoiceCommand.active; }
    if (_has(_PASSIVE_EN) || _has(_PASSIVE_AR)) { if (kSttDebug) debugPrint('[CMD] PASSIVE "$raw"'); return VoiceCommand.passive; }
    if (_has(_STOP_EN) || _has(_STOP_AR))       { if (kSttDebug) debugPrint('[CMD] STOP "$raw"');    return VoiceCommand.stop; }
    if (kSttDebug) debugPrint('[CMD] NONE "$raw"');
    return VoiceCommand.none;
  }

  String _canon(String code) => code.replaceAll('_', '-').toLowerCase();

  Future<String> _pickBestLocale(String? preferred) async {
    try {
      final List<stt.LocaleName> avail = await _speech.locales();
      final sys = await _speech.systemLocale();
      final list = avail.map((e) => e.localeId).toList();
      final want = _canon(preferred ?? sys?.localeId ?? _localeId);

      for (final id in list) { if (_canon(id) == want) return id; }
      if (want.startsWith('ar')) { for (final id in list) { if (_canon(id).startsWith('ar')) return id; } }
      if (want.startsWith('en')) { for (final id in list) { if (_canon(id).startsWith('en')) return id; } }
      if (sys != null) return sys.localeId;
      return list.isNotEmpty ? list.first : _localeId;
    } catch (e) {
      if (kSttDebug) debugPrint('[STT] _pickBestLocale error: $e');
      return _localeId;
    }
  }

  Future<bool> init({String? preferredLocale}) async {
    if (_inited) return _available;
    if (kSttDebug) debugPrint('[STT] init()…');
    _available = await _speech.initialize(
      onError:  (e) { if (kSttDebug) debugPrint('[STT] error: ${e.errorMsg}'); },
      onStatus: (s) { if (kSttDebug) debugPrint('[STT] status: $s'); },
    );
    _inited = true;
    if (!_available) {
      if (kSttDebug) debugPrint('[STT] initialize → NOT available');
      return false;
    }
    _localeId = await _pickBestLocale(preferredLocale ?? _localeId);
    if (kSttDebug) debugPrint('[STT] ready, locale=$_localeId');
    return true;
    }

  void setLocale(String localeId) {
    _localeId = localeId;
    if (kSttDebug) debugPrint('[STT] setLocale → $_localeId');
  }

  Future<bool> start({
    void Function(String)? onPartial,
    void Function(String)? onFinal,
    String? localeId,
    Duration listenFor = const Duration(seconds: 8),
    Duration pauseFor  = const Duration(milliseconds: 1200),
  }) async {
    final okInit = await init(preferredLocale: localeId);
    if (!okInit || !_available) return false;
    if (_listening) { await stop(); }

    final chosenLocale = await _pickBestLocale(localeId ?? _localeId);
    _localeId = chosenLocale;

    if (kSttDebug) {
      debugPrint('[STT] start(listenFor=${listenFor.inMilliseconds}ms, '
        'pauseFor=${pauseFor.inMilliseconds}ms, locale=$chosenLocale, partial=true)');
    }

    final okDynamic = await _speech.listen(
      onResult: (res) {
        final text = res.recognizedWords.trim();
        if (text.isEmpty) return;
        if (res.finalResult) {
          onFinal?.call(text);
        } else {
          onPartial?.call(text);
        }
      },
      partialResults: true,
      localeId: chosenLocale,
      listenFor: listenFor,
      pauseFor:  pauseFor,
      cancelOnError: true,
      listenMode: stt.ListenMode.dictation,
    );

    await Future.delayed(const Duration(milliseconds: 50));
    final started = (okDynamic == true) || _speech.isListening;
    _listening = started;
    if (kSttDebug) debugPrint('[STT] listen() → started=$started');
    return started;
  }

  Future<void> stop() async {
    try { await _speech.stop(); } catch (_) {}
    _listening = false;
  }

  Future<void> cancel() async {
    try { await _speech.cancel(); } catch (_) {}
    _listening = false;
  }
}