import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

/// ====== ELEVENLABS SECRETS (fixed to your request) ======
const String kElevenApiKey  = 'sk_abd55db64a5357b2cee5042604c5897fdee71e6ce907da97';
const String kElevenVoiceId = 'JBFqnCBsd6RMkjVDRZzb';
const String kElevenModelId = 'eleven_flash_v2_5';
/// ========================================================

class TtsConfig {
  final String apiKey;
  final String voiceId;
  final String modelId;
  final double speed;           // 0.7..1.2
  final double stability;       // 0..1
  final double similarityBoost; // 0..1
  final double style;           // 0..1
  final bool speakerBoost;

  const TtsConfig({
    required this.apiKey,
    required this.voiceId,
    this.modelId = kElevenModelId,
    this.speed = 1.18,
    this.stability = 0.7,
    this.similarityBoost = 0.85,
    this.style = 0.0,
    this.speakerBoost = true,
  });

  Map<String, dynamic> toJson(String text) {
    final spd = speed.clamp(0.7, 1.2);
    return {
      "text": text,
      "model_id": modelId,
      "language_code": "ar",
      "output_format": "mp3_22050_32",
      "voice_settings": {
        "stability": stability,
        "similarity_boost": similarityBoost,
        "style": style,
        "use_speaker_boost": speakerBoost,
        "speed": spd,
      }
    };
  }
}

class Tts {
  Tts._();
  static final Tts i = Tts._();

  final _player = AudioPlayer();
  TtsConfig _cfg = const TtsConfig(apiKey: kElevenApiKey, voiceId: kElevenVoiceId);

  bool _started = false;

  DateTime? _refT0;
  void setRefTime([DateTime? t]) => _refT0 = t ?? DateTime.now();

  bool _isPlaying = false;
  bool _isFetching = false;
  String? _pendingText;

  void init({TtsConfig? config}) {
    if (_started) return;
    // Force using your key
    final base = config ?? _cfg;
    _cfg = TtsConfig(
      apiKey: kElevenApiKey.trim(),
      voiceId: base.voiceId,
      modelId: base.modelId,
      speed: base.speed,
      stability: base.stability,
      similarityBoost: base.similarityBoost,
      style: base.style,
      speakerBoost: base.speakerBoost,
    );
    _started = true;
    final head = _cfg.apiKey.length >= 6 ? _cfg.apiKey.substring(0,6) : _cfg.apiKey;
    debugPrint('[TTS] worker started | key=$head… len=${_cfg.apiKey.length}');
  }

  Future<void> dispose() async {
    try { await _player.dispose(); } catch (_) {}
  }

  @Deprecated('Use speakQueued or speakNow')
  Future<void> speak(String text) => speakQueued(text, replacePending: true);

  /// Queued, never cuts current playback. Keeps only the latest pending line.
  Future<void> speakQueued(String text, {bool replacePending = true}) async {
    if (!_started) init();

    if (_isPlaying || _isFetching) {
      _pendingText = text; // keep latest only
      return;
    }

    await _playText(text);

    while (_pendingText != null) {
      final next = _pendingText!;
      _pendingText = null;
      await _playText(next);
    }
  }

  /// Interrupt anything and play now.
  Future<void> speakNow(String text) async {
    if (!_started) init();
    await cancel();
    _pendingText = null;
    await _playText(text);
  }

  Future<void> cancel() async {
    try { await _player.stop(); } catch (_) {}
    _isPlaying = false;
    debugPrint('[TTS] ✋ cancel — stopped current audio');
  }

  Future<void> _playText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    _isFetching = true;
    final enqAt = DateTime.now();

    try {
      final url = Uri.parse('https://api.elevenlabs.io/v1/text-to-speech/${_cfg.voiceId}');
      final req = http.Request('POST', url);

      // ✅ Only these headers; also explicitly remove any Authorization
      req.headers['xi-api-key']   = _cfg.apiKey.trim();
      req.headers['accept']       = 'audio/mpeg';
      req.headers['content-type'] = 'application/json';
      req.headers.remove('authorization');
      req.headers.remove('Authorization');

      req.body = jsonEncode(_cfg.toJson(trimmed));

      debugPrint('[TTS] ▶ start len=${trimmed.length} chars');
      if (_refT0 != null) {
        final now = DateTime.now();
        debugPrint('[TTS]   enqueue→start=${now.difference(enqAt).inMilliseconds}ms | '
                   'SPACE→start=${now.difference(_refT0!).inMilliseconds}ms');
      }

      final client = http.Client();
      http.Response resp;
      try {
        final streamed = await client.send(req);
        resp = await http.Response.fromStream(streamed);
      } finally {
        client.close();
      }

      if (resp.statusCode != 200) {
        debugPrint('[TTS] ✖ http ${resp.statusCode}: ${resp.body}');
        _isFetching = false;
        return;
      }

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/tts_${DateTime.now().millisecondsSinceEpoch}.mp3');
      await file.writeAsBytes(resp.bodyBytes, flush: true);

      _isFetching = false;
      _isPlaying = true;

      await _player.setFilePath(file.path);
      await _player.play();

      final end = DateTime.now();
      debugPrint('[TTS] ■ end | speak=${end.difference(enqAt).inMilliseconds}ms');
    } catch (e) {
      debugPrint('[TTS] ✖ error: $e');
    } finally {
      _isFetching = false;
      _isPlaying = false;
    }
  }
}