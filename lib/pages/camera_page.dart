import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:blind_assist/API/api_service.dart';
import 'package:blind_assist/pages/tts.dart' as tts;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show compute, debugPrint, debugPrintSynchronously;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:blind_assist/pages/stt.dart';
import 'package:blind_assist/pages/advanced_settings_page.dart';

enum Mode { idle, passive, active }

class CameraPage extends StatefulWidget {
  const CameraPage({
    super.key,
    required this.apiPassive,
    required this.apiActive,
  });

  final ApiService apiPassive;
  final ApiService apiActive;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  List<CameraDescription>? _cams;
  CameraController? _ctrl;
  Future<void>? _initFut;
  String? _err;

  Mode _mode = Mode.idle;
  bool _busy = false;

  Timer? _timer;
  StreamSubscription<String>? _sub;

  // Basic (and overlay guides)
  bool _showTune = false;
  bool _showGuides = false;
  bool _zonesInited = false;
  RangeValues _centerWin = const RangeValues(0.23, 0.72);
  double _leftMax = 0.23;
  double _rightMin = 0.72;
  double _floorY = 0.70;

  // Advanced (state edited in a separate page)
  int _topK = 3;
  double _confTh = 0.30;
  int _intervalMs = 700;
  String _activeStyle = 'short'; // short | medium | long

  // Passive speech cooldown / de-dupe (tweakable)
  DateTime? _lastPassiveSaidAt;
  String _lastPassiveText = '';
  Duration _passiveCooldown = const Duration(seconds: 3);
  Duration _passiveRepeat   = const Duration(seconds: 8);

  bool _sttListening = false;

  bool get _isArabic {
    final ctx = context;
    if (!mounted) return false;
    return Localizations.localeOf(ctx).languageCode.toLowerCase() == 'ar';
  }

  String _t(String en, String ar) => _isArabic ? ar : en;

  String _short(String s, [int max = 120]) =>
      (s.length <= max) ? s : '${s.substring(0, max)}…';

  @override
  void initState() {
    super.initState();
    _installUnthrottledDebugPrint();
    debugPrint('=== CameraPage.initState ===');
    tts.Tts.i.init(); // worker only
    _setup();
  }

  // ــــــــــــــــ Logging hook --ـــــــــــــــ  
  void _installUnthrottledDebugPrint() {
    debugPrint = (String? message, {int? wrapWidth}) {
      final ts = DateTime.now().toIso8601String().substring(11, 23); // HH:mm:ss.mmm
      debugPrintSynchronously('[$ts] ${message ?? ""}', wrapWidth: wrapWidth);
    };
    debugPrint('[[ logging: sync, no-throttle, timestamped ]]');
  }

  Future<void> _setup() async {
    try {
      _cams = await availableCameras();
      if (_cams!.isEmpty) {
        setState(() => _err = _t('No cameras', 'ما فيه كاميرات'));
        return;
      }
      final cam = _cams!.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => _cams!.first,
      );
      debugPrint('[SETUP] cameras=${_cams!.length} pick="${cam.name}"');
      await _openCam(cam);
    } catch (e) {
      debugPrint('[SETUP] error: $e');
      setState(() => _err = '$e');
    }
  }

  Future<void> _openCam(CameraDescription cam) async {
    debugPrint('[CAM] open "${cam.name}"');
    _timer?.cancel();
    _sub?.cancel();
    _mode = Mode.idle;
    await _ctrl?.dispose();

    _ctrl = CameraController(
      cam,
      Platform.isIOS ? ResolutionPreset.high : ResolutionPreset.veryHigh,
      enableAudio: false,
    );
    _initFut = _ctrl!.initialize();
    await _initFut;

    if (_ctrl!.value.previewSize != null) {
      final pv = _ctrl!.value.previewSize!;
      final rawAspect = pv.width / pv.height;
      final phoneLike = rawAspect < 1.5; // ~4:3
      debugPrint('[CAM] preview=${pv.width}x${pv.height} rawAspect=$rawAspect phoneLike=$phoneLike');

      if (!_zonesInited) {
        setState(() {
          if (phoneLike) {
            _centerWin = const RangeValues(0.30, 0.70);
            _leftMax = 0.42;
            _rightMin = 0.58;
          } else {
            _centerWin = const RangeValues(0.23, 0.72);
            _leftMax = 0.23;
            _rightMin = 0.72;
          }
          _floorY = 0.70;
          _zonesInited = true;
        });
        debugPrint('[ZONES] init center=(${_centerWin.start},${_centerWin.end}) '
                   'leftMax=$_leftMax rightMin=$_rightMin floorY=$_floorY');
      }
    }

    _pushZones(via: 'openCam', notify: false);
    _pushSettings(via: 'openCam', notify: false);

    if (mounted) setState(() {});
    debugPrint('✅ ${cam.name} ready (${_ctrl!.value.previewSize})');
  }

  // JPEG compress 640×640
  Future<Uint8List> _compressed(XFile pic) async =>
      compute(_isoCompress, await pic.readAsBytes());

  static Uint8List _isoCompress(Uint8List src) {
    final im = img.decodeImage(src)!;
    final sq = img.copyResizeCropSquare(im, size: 640);
    return Uint8List.fromList(img.encodeJpg(sq, quality: 80));
  }

  // Snap & send
  Future<void> _snap(ApiService api, String tag) async {
    if (_busy || _ctrl == null || !_ctrl!.value.isInitialized) return;
    _busy = true;
    final startedAt = DateTime.now();
    try {
      final pic = await _ctrl!.takePicture();
      final data = await _compressed(pic);
      debugPrint('[SNAP][$tag] took=${DateTime.now().difference(startedAt).inMilliseconds}ms '
                 'bytes=${data.lengthInBytes}');
      api.sendBytes(data);
      debugPrint('📤[$tag] ${data.lengthInBytes} B');
    } catch (e) {
      debugPrint('❌[$tag] $e');
    } finally {
      _busy = false;
    }
  }

  bool _shouldSpeakPassive(String t) {
    final now = DateTime.now();
    final since = _lastPassiveSaidAt == null
        ? const Duration(days: 999)
        : now.difference(_lastPassiveSaidAt!);
    final changed = t != _lastPassiveText;

    debugPrint('[PASSIVE] since=${since.inMs}ms changed=$changed '
               'cooldown=${_passiveCooldown.inMs} repeat=${_passiveRepeat.inMs}');

    if (since < _passiveCooldown) return false;
    if (!changed && since < _passiveRepeat) return false;

    _lastPassiveSaidAt = now;
    _lastPassiveText   = t;
    return true;
  }

  // ===== Helpers: snackbar + push =====
  void _notify(String msg) {
    debugPrint('[UI] SnackBar → $msg');
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(milliseconds: 900)),
    );
  }

  void _pushZones({String? via, bool notify = false}) {
    final payload = {
      "type": "zones",
      "center_min": _centerWin.start,
      "center_max": _centerWin.end,
      "left_max": _leftMax,
      "right_min": _rightMin,
      "floor_y": _floorY,
    };
    debugPrint('[push] zones ${via != null ? "($via)" : ""} → $payload');
    try {
      widget.apiPassive.sendControl(payload);
      widget.apiActive.sendControl(payload);
      if (notify) _notify('✓ Zones pushed${via != null ? " ($via)" : ""}');
    } catch (e) {
      debugPrint('[push] zones error: $e');
    }
  }

  void _pushSettings({String? via, bool notify = false}) {
    final payload = {
      "type": "settings",
      "passive": {
        "conf": _confTh,
        "max_items": _topK,
        "locale": _isArabic ? "ar" : "en", // passive locale follows UI language
      },
      "active":  {
        "style": _activeStyle,
        "locale": _isArabic ? "ar" : "en",
      },
    };
    debugPrint('[push] settings ${via != null ? "($via)" : ""} → $payload');
    try {
      widget.apiPassive.sendControl(payload);
      widget.apiActive.sendControl(payload);
      if (notify) _notify('✓ Settings pushed${via != null ? " ($via)" : ""}');
    } catch (e) {
      debugPrint('[push] settings error: $e');
    }
  }

  // Build a default prompt based on chosen style (for /ws/active)
  String _activePrompt() {
    if (_isArabic) {
      switch (_activeStyle) {
        case 'medium': return 'صف المشهد بجملة واحدة قصيرة (≤ 15 كلمة).';
        case 'long':   return 'صف المشهد بجملتين بوضوح واختصار.';
        default:       return 'صف المشهد بإيجاز شديد.';
      }
    } else {
      switch (_activeStyle) {
        case 'medium': return 'Describe the scene in one short sentence (≤ 15 words).';
        case 'long':   return 'Describe the scene in 1–2 concise sentences.';
        default:       return 'Briefly describe the scene.';
      }
    }
  }

  // Passive mode
  void _startPassive() {
    if (_mode == Mode.passive) return;
    debugPrint('[MODE] request → PASSIVE');
    _timer?.cancel();
    _sub?.cancel();

    _sub = widget.apiPassive.sentenceStream().listen((t) {
      debugPrint('🔊 passive: $t');
      if (_sttListening) {
        debugPrint('[PASSIVE] muted (listening)');
        return;
      }
      if (_shouldSpeakPassive(t)) {
        debugPrint('[TTS] queued (passive) → "${_short(t)}"');
        tts.Tts.i.speakQueued(t, replacePending: true);
      } else {
        debugPrint('[PASSIVE] skip speak (cooldown/duplicate)');
      }
    });

    // >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
    // Ensure backend receives the current passive locale (and other settings)
    // AFTER the socket is connected, otherwise it keeps its default.
    try {
      widget.apiPassive.sendControl({
        "type": "settings",
        "passive": {
          "conf": _confTh,
          "max_items": _topK,
          "locale": _isArabic ? "ar" : "en",
        },
      });
      widget.apiPassive.sendControl({
        "type": "zones",
        "center_min": _centerWin.start,
        "center_max": _centerWin.end,
        "left_max": _leftMax,
        "right_min": _rightMin,
        "floor_y": _floorY,
      });
      debugPrint('[PASSIVE] settings+zones resent on start');
    } catch (e) {
      debugPrint('[PASSIVE] settings send error: $e');
    }
    // <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<

    _timer = Timer.periodic(
      Duration(milliseconds: _intervalMs),
      (_) => _snap(widget.apiPassive, 'P'),
    );
    debugPrint('[MODE] → PASSIVE | interval=${_intervalMs}ms');
    setState(() => _mode = Mode.passive);
  }

  void _stopPassive() {
    debugPrint('[MODE] request → IDLE (stop passive)');
    _timer?.cancel();
    _sub?.cancel();
    _lastPassiveSaidAt = null;
    debugPrint('[MODE] → IDLE (passive stopped)');
    setState(() => _mode = Mode.idle);
  }

  // Active once
  Future<void> _runActive() async {
    final wasPassive = (_mode == Mode.passive);
    if (wasPassive) _stopPassive();

    setState(() => _mode = Mode.active);
    debugPrint('[MODE] → ACTIVE (single)');

    await tts.Tts.i.cancel();
    tts.Tts.i.setRefTime();

    bool delivered = false;
    widget.apiActive.listenOnce((t) {
      if (delivered) return;
      delivered = true;
      debugPrint('🔊 active: $t');
      debugPrint('[TTS] speakNow (active) → "${_short(t)}"');
      tts.Tts.i.speakNow(t);
    });

    await _snap(widget.apiActive, 'A');

    if (wasPassive) {
      _startPassive();
    } else {
      setState(() => _mode = Mode.idle);
      debugPrint('[MODE] → IDLE (active finished)');
    }
  }

  // ــــــــــــــــ أوامر صوتية (Active/Passive/Stop/Ask) ــــــــــــــــ
  Future<void> _handleVoiceCommand(String text) async {
    final cmd = SttService.i.classifyCommand(text);
    debugPrint('[STT→CMD] "$text" → $cmd');

    switch (cmd) {
      case VoiceCommand.active:
        debugPrint('[CMD] ACTIVE → runActive()');
        try {
          widget.apiActive.sendControl({
            "type": "settings",
            "active": {"style": _activeStyle, "locale": _isArabic ? "ar" : "en"}
          });
          widget.apiActive.sendControl({
            "type": "prompt",
            "text": _activePrompt(),
            "locale": _isArabic ? "ar" : "en",
          });
        } catch (e) { debugPrint('[active] send error: $e'); }
        await _runActive();
        return;

      case VoiceCommand.passive:
        debugPrint('[CMD] PASSIVE → startPassive()');
        _startPassive();
        return;

      case VoiceCommand.stop:
        debugPrint('[CMD] STOP → cancel TTS + stop passive if any');
        await tts.Tts.i.cancel();
        if (_mode == Mode.passive) _stopPassive();
        return;

      case VoiceCommand.none:
        debugPrint('[CMD] NONE → treat as ASK prompt');
        try {
          widget.apiActive.sendControl({
            "type": "settings",
            "active": {"style": _activeStyle, "locale": _isArabic ? "ar" : "en"}
          });
          widget.apiActive.sendControl({
            "type": "prompt",
            "text": text,
            "locale": _isArabic ? "ar" : "en",
          });
          debugPrint('[active] prompt sent from voice');
        } catch (e) { debugPrint('[active] prompt send error: $e'); }
        if (_mode != Mode.active) {
          await tts.Tts.i.cancel();
          await _runActive();
        }
        return;
    }
  }

  @override
  Widget build(BuildContext ctx) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          centerTitle: true,
          title: Text(_t('Camera', 'الكاميرا')),
          actions: [
            IconButton(
              tooltip: _showGuides
                  ? _t('Hide guides', 'إخفاء الخطوط')
                  : _t('Show guides', 'إظهار الخطوط'),
              icon: Icon(_showGuides ? Icons.visibility : Icons.visibility_off),
              onPressed: () {
                setState(() => _showGuides = !_showGuides);
                debugPrint('[UI] guides → ${_showGuides ? "ON" : "OFF"}');
              },
            ),
            IconButton(
              tooltip: _showTune
                  ? _t('Hide tuning', 'إخفاء الإعدادات')
                  : _t('Show tuning', 'إظهار الإعدادات'),
              icon: const Icon(Icons.tune),
              onPressed: () {
                setState(() => _showTune = !_showTune);
                debugPrint('[UI] tuningPanel → ${_showTune ? "SHOW" : "HIDE"}');
              },
            ),
          ],
        ),
        body: _err != null
            ? Center(child: Text(_err!, style: const TextStyle(color: Colors.red)))
            : (_ctrl == null)
                ? const Center(child: CircularProgressIndicator())
                : FutureBuilder(
                    future: _initFut,
                    builder: (_, s) {
                      if (s.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          _previewContain(),
                          if (_showTune) _tuningPanel(),
                          _controls(),
                        ],
                      );
                    },
                  ),
      );

  Widget _previewContain() {
    final pv = _ctrl!.value.previewSize!;
    final aspect = pv.height / pv.width; // previewSize is landscape
    return Center(
      child: AspectRatio(
        aspectRatio: aspect,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CameraPreview(_ctrl!),
            if (_showGuides)
              IgnorePointer(
                child: CustomPaint(
                  painter: DebugLinesPainter(
                    centerMin: _centerWin.start,
                    centerMax: _centerWin.end,
                    leftMax: _leftMax,
                    rightMin: _rightMin,
                    floorY: _floorY,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Bottom controls
  Widget _controls() => Positioned(
        bottom: 20,
        left: 12,
        right: 12,
        child: Row(
          children: [
            // Passive
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _mode == Mode.passive ? Colors.red : Colors.blue,
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _mode == Mode.passive ? _stopPassive : _startPassive,
                child: Text(
                  _mode == Mode.passive ? _t('Stop', 'إيقاف') : _t('Passive', 'سلبي'),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Active once
            Expanded(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _mode == Mode.active ? null : () async {
                  debugPrint('[UI] Active tapped');
                  try {
                    final prompt = _activePrompt();
                    widget.apiActive.sendControl({
                      "type": "settings",
                      "active": {"style": _activeStyle, "locale": _isArabic ? "ar" : "en"}
                    });
                    widget.apiActive.sendControl({
                      "type": "prompt",
                      "text": prompt,
                      "locale": _isArabic ? "ar" : "en",
                    });
                    debugPrint('[active] style=$_activeStyle, prompt="${_short(prompt)}"');
                  } catch (e) {
                    debugPrint('[active] settings/prompt send error: $e');
                  }
                  await _runActive();
                },
                child: Text(_t('Active', 'وصف الآن')),
              ),
            ),
            const SizedBox(width: 12),

            // Hold to Speak (long-press)
            Expanded(
              child: Semantics(
                button: true,
                label: _t('Hold to Speak', 'اضغط مطوّل وتكلّم'),
                child: GestureDetector(
                  onLongPressStart: (_) async {
                    _sttListening = true;
                    await tts.Tts.i.cancel();
                    debugPrint('[STT] start (locale=${_isArabic ? 'ar-SA' : 'en-US'})');
                    final ok = await SttService.i.start(
                      localeId: _isArabic ? 'ar-SA' : 'en-US',
                      onPartial: (p) {
                        debugPrint('[STT] partial: $p');
                        debugPrint('🔊 [USER-PARTIAL] $p');
                      },
                      onFinal: (text) async {
                        debugPrint('[STT] final: $text');
                        debugPrint('🔊 [USER-FINAL]  $text');
                        await _handleVoiceCommand(text);
                      },
                    );
                    debugPrint('[STT] started=$ok');
                    if (mounted) setState(() {});
                  },
                  onLongPressEnd: (_) async {
                    debugPrint('[STT] stop() requested');
                    await SttService.i.stop();
                    _sttListening = false;
                    if (mounted) setState(() {});
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: _sttListening
                          ? Colors.deepPurple
                          : Colors.deepPurple.withOpacity(.85),
                      border: Border.all(
                        color: _sttListening ? Colors.white70 : Colors.white24,
                        width: _sttListening ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(width: 6),
                        Text(
                          _sttListening ? _t('Listening…', 'جالس أسمع…') : _t('Speak', 'تكلّم'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  // ======= BASIC tuning panel ONLY + big “Advanced” button =======
  Widget _tuningPanel() {
    String pct(double v) => '${(v * 100).toStringAsFixed(0)}%';

    Text _cap(String en, String ar) => Text(
          _t(en, ar),
          style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.25),
        );

    return Positioned(
      top: 10,
      left: 10,
      right: 10,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header (safe, no overflow)
            Row(
              children: [
                const Icon(Icons.grid_3x3, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t('Tuning (CENTER/LEFT/RIGHT/FLOOR)', 'الإعدادات (الوسط/اليسار/اليمين/الأرض)'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () { _resetZonesToDefault(); _pushZones(via: 'Reset', notify: true); },
                  child: Text(_t('Reset', 'إعادة ضبط'), style: const TextStyle(color: Colors.white)),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Big clear Advanced button
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.tune),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    _t('Advanced settings', 'الإعدادات المتقدّمة'),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                onPressed: () async {
                  debugPrint('[UI] open AdvancedSettingsPage');
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AdvancedSettingsPage(
                        topK: _topK,
                        conf: _confTh,
                        intervalMs: _intervalMs,
                        cooldownSec: _passiveCooldown.inSeconds,
                        repeatSec: _passiveRepeat.inSeconds,
                        activeStyle: _activeStyle,
                        isArabic: _isArabic,
                      ),
                    ),
                  );
                  debugPrint('[ADV] popped with: $result');
                  if (result is AdvancedSettingsResult) {
                    setState(() {
                      _topK = result.topK;
                      _confTh = result.conf;
                      _intervalMs = result.intervalMs;
                      _passiveCooldown = Duration(seconds: result.cooldownSec);
                      _passiveRepeat   = Duration(seconds: result.repeatSec);
                      _activeStyle = result.activeStyle;
                    });
                    debugPrint('[ADV] applied → topK=$_topK conf=$_confTh '
                               'interval=$_intervalMs cooldown=${_passiveCooldown.inSec}s '
                               'repeat=${_passiveRepeat.inSec}s style=$_activeStyle');
                    _pushSettings(via: 'Advanced', notify: true);
                    if (_mode == Mode.passive) {
                      _timer?.cancel();
                      _timer = Timer.periodic(
                        Duration(milliseconds: _intervalMs),
                        (_) => _snap(widget.apiPassive, 'P'),
                      );
                      debugPrint('[passive] interval updated → ${_intervalMs}ms');
                    }
                  }
                },
              ),
            ),
            const SizedBox(height: 12),

            // CENTER_WIN
            Text(
              '${_t("CENTER_WIN", "نطاق الوسط")}: ${pct(_centerWin.start)}  →  ${pct(_centerWin.end)}',
              style: const TextStyle(color: Colors.white),
            ),
            RangeSlider(
              values: _centerWin,
              min: 0.10, max: 0.90, divisions: 80,
              onChanged: (v) => setState(() => _centerWin = v),
              onChangeEnd: (_) => _pushZones(via: 'CENTER_WIN', notify: true),
            ),
            _cap(
              'Window considered as center. Wider = more forgiving; narrower = stricter.',
              'النطاق اللي نعتبره قدّامك. لو وسّعته يصير أهدى، ولو ضيّقته يصير أدقّ.',
            ),
            const SizedBox(height: 8),

            // LEFT_MAX
            Text(
              '${_t("LEFT_MAX", "حدّ اليسار")}: ${pct(_leftMax)}',
              style: const TextStyle(color: Colors.white),
            ),
            Slider(
              value: _leftMax, min: 0.20, max: 0.50, divisions: 60,
              onChanged: (v) => setState(() => _leftMax = v),
              onChangeEnd: (_) => _pushZones(via: 'LEFT_MAX', notify: true),
            ),
            _cap(
              'Everything left of this line is the "left zone".',
              'كل اللي يسار هالخط يعتبر منطقة يسار.',
            ),
            const SizedBox(height: 8),

            // RIGHT_MIN
            Text(
              '${_t("RIGHT_MIN", "حدّ اليمين")}: ${pct(_rightMin)}',
              style: const TextStyle(color: Colors.white),
            ),
            Slider(
              value: _rightMin, min: 0.50, max: 0.80, divisions: 60,
              onChanged: (v) => setState(() => _rightMin = v),
              onChangeEnd: (_) => _pushZones(via: 'RIGHT_MIN', notify: true),
            ),
            _cap(
              'Everything right of this line is the "right zone".',
              'كل اللي يمين هالخط يعتبر منطقة يمين.',
            ),
            const SizedBox(height: 8),

            // FLOOR_Y
            Text(
              '${_t("FLOOR_Y", "خطّ الأرض")}: ${pct(_floorY)}',
              style: const TextStyle(color: Colors.white),
            ),
            Slider(
              value: _floorY, min: 0.40, max: 0.90, divisions: 50,
              onChanged: (v) => setState(() => _floorY = v),
              onChangeEnd: (_) => _pushZones(via: 'FLOOR_Y', notify: true),
            ),
            _cap(
              'Horizontal line used as floor reference. Lower = sees more ground.',
              'خط أفقي نعتبره حدود الأرض. لو نزلته يشوف أرض أكثر.',
            ),
          ],
        ),
      ),
    );
  }

  void _resetZonesToDefault() {
    if (_ctrl?.value.previewSize == null) return;
    final pv = _ctrl!.value.previewSize!;
    final rawAspect = pv.width / pv.height;
    final phoneLike = rawAspect < 1.5;

    setState(() {
      if (phoneLike) {
        _centerWin = const RangeValues(0.30, 0.70);
        _leftMax = 0.42;
        _rightMin = 0.58;
      } else {
        _centerWin = const RangeValues(0.23, 0.72);
        _leftMax = 0.23;
        _rightMin = 0.72;
      }
      _floorY = 0.70;
    });

    debugPrint('RESET -> CENTER_WIN=[${_centerWin.start}, ${_centerWin.end}], '
        'LEFT_MAX=$_leftMax, RIGHT_MIN=$_rightMin, FLOOR_Y=$_floorY');
    _pushZones(via: 'Reset', notify: true);
  }

  @override
  void dispose() {
    debugPrint('=== CameraPage.dispose ===');
    _timer?.cancel();
    _sub?.cancel();
    _ctrl?.dispose();
    widget.apiPassive.dispose();
    widget.apiActive.dispose();
    super.dispose();
  }
}

// ——— tiny duration helpers for prettier logs ———
extension _D on Duration {
  int get inMs => inMilliseconds;
  int get inSec => inSeconds;
}

/* ───────── Debug painter (kept English for dev overlay) ───────── */
class DebugLinesPainter extends CustomPainter {
  DebugLinesPainter({
    required this.centerMin,
    required this.centerMax,
    required this.leftMax,
    required this.rightMin,
    required this.floorY,
  });

  final double centerMin, centerMax, leftMax, rightMin, floorY;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final xMid = w * 0.5, xLeft = w * leftMax, xRight = w * rightMin;
    final xC1 = w * centerMin, xC2 = w * centerMax, yFloor = h * floorY;

    final paintMid   = Paint()..color = const Color(0xFFFFFF00)..strokeWidth = 2;
    final paintLeft  = Paint()..color = const Color(0xFF0066FF)..strokeWidth = 2;
    final paintRight = Paint()..color = const Color(0xFFFF3333)..strokeWidth = 2;
    final paintFloor = Paint()..color = const Color(0xFFBB33FF)..strokeWidth = 2;

    final centerShade = Paint()..color = const Color(0x33FFFF00);
    canvas.drawRect(Rect.fromLTWH(xC1, 0, (xC2 - xC1), h), centerShade);

    canvas.drawLine(Offset(xMid, 0),   Offset(xMid, h),  paintMid);
    canvas.drawLine(Offset(xLeft, 0),  Offset(xLeft, h), paintLeft);
    canvas.drawLine(Offset(xRight, 0), Offset(xRight, h),paintRight);
    canvas.drawLine(Offset(xC1, 0),    Offset(xC1, h),   paintMid..strokeWidth=1);
    canvas.drawLine(Offset(xC2, 0),    Offset(xC2, h),   paintMid);
    canvas.drawLine(Offset(0, yFloor), Offset(w, yFloor), paintFloor);

    final tpStyle = const TextStyle(color: Colors.white, fontSize: 11);
    _text(canvas, 'L', Offset(xLeft + 4, 8), tpStyle);
    _text(canvas, 'MID', Offset(xMid + 4, 8), tpStyle);
    _text(canvas, 'R', Offset(xRight + 4, 8), tpStyle);
    _text(canvas, 'CENTER WIN', Offset(xC1 + 4, 24), tpStyle);
    _text(canvas, 'FLOOR', Offset(6, yFloor - 6), tpStyle);
  }

  void _text(Canvas c, String s, Offset p, TextStyle st) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: st),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, p);
  }

  @override
  bool shouldRepaint(covariant DebugLinesPainter o) =>
      centerMin != o.centerMin || centerMax != o.centerMax ||
      leftMax != o.leftMax || rightMin != o.rightMin || floorY != o.floorY;
}




