import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

class LecturaVozService {
  LecturaVozService._();

  static final LecturaVozService instance = LecturaVozService._();
  final FlutterTts _tts = FlutterTts();
  final ValueNotifier<bool> leyendo = ValueNotifier<bool>(false);
  bool _inicializado = false;
  Future<void>? _inicializando;

  Future<void> _inicializar() async {
    if (_inicializado) return;
    final actual = _inicializando;
    if (actual != null) return actual;
    final inicializacion = _configurar();
    _inicializando = inicializacion;
    try {
      await inicializacion;
    } finally {
      if (identical(_inicializando, inicializacion)) {
        _inicializando = null;
      }
    }
  }

  Future<void> _configurar() async {
    try {
      await _tts.setLanguage('es-MX');
    } catch (_) {
      await _tts.setLanguage('es-ES');
    }
    await _tts.setSpeechRate(0.42);
    await _tts.setPitch(1.0);
    await _tts.awaitSpeakCompletion(true);
    _inicializado = true;
  }

  Future<void> leer(String texto) async {
    final String limpio = texto.trim();
    if (limpio.isEmpty) return;
    await _inicializar();
    await detener();
    leyendo.value = true;
    try {
      for (final fragmento in _dividirTexto(limpio)) {
        await _tts.speak(fragmento);
      }
    } finally {
      leyendo.value = false;
    }
  }

  List<String> _dividirTexto(String texto) {
    final palabras = texto.split(RegExp(r'\s+'));
    final fragmentos = <String>[];
    var actual = '';
    for (final palabra in palabras) {
      if (actual.isNotEmpty && actual.length + palabra.length + 1 > 280) {
        fragmentos.add(actual);
        actual = '';
      }
      if (palabra.length > 280) {
        for (var inicio = 0; inicio < palabra.length; inicio += 280) {
          final fin = inicio + 280 < palabra.length
              ? inicio + 280
              : palabra.length;
          if (actual.isNotEmpty) {
            fragmentos.add(actual);
            actual = '';
          }
          fragmentos.add(palabra.substring(inicio, fin));
        }
      } else {
        actual = actual.isEmpty ? palabra : '$actual $palabra';
      }
    }
    if (actual.isNotEmpty) fragmentos.add(actual);
    return fragmentos;
  }

  Future<void> detener() async {
    await _tts.stop();
    leyendo.value = false;
  }

  Future<void> dispose() async {
    await _tts.stop();
    leyendo.value = false;
  }
}
