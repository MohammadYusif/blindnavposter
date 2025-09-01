import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:web_socket_channel/status.dart' as ws_status;

typedef SentenceCB = void Function(String);

class ApiService {
  ApiService(String url) : _ch = WebSocketChannel.connect(Uri.parse(url)) {
    _bCast = _ch.stream.asBroadcastStream();
  }

  final WebSocketChannel _ch;
  late final Stream _bCast;

  // Send a JPEG (binary frame)
  void sendBytes(Uint8List bytes) => _ch.sink.add(bytes);

  // Send JSON control (e.g. zones tuning)
  void sendControl(Map<String, dynamic> data) {
    try {
      final jsonStr = jsonEncode(data);
      _ch.sink.add(jsonStr);                       // text frame
      debugPrint('[push] $jsonStr');
    } catch (e) {
      debugPrint('sendControl error: $e');
    }
  }

  // One sentence then auto-cancel
  void listenOnce(SentenceCB onSentence) {
    late StreamSubscription sub;
    sub = _bCast.listen((m) {
      try {
        final map = jsonDecode(m as String);
        if (map['type'] == 'partial') {
          onSentence(map['text'] as String);
          sub.cancel();
        }
      } catch (_) {/* ignore non-JSON */}
    });
  }

  // Continuous passive sentences
  Stream<String> sentenceStream() async* {
    await for (final m in _bCast) {
      try {
        final map = jsonDecode(m as String);
        if (map['type'] == 'partial') yield map['text'] as String;
      } catch (_) {/* ignore */}
    }
  }

  void dispose() => _ch.sink.close(ws_status.normalClosure);
}