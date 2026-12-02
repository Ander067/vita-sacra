import 'package:flutter_test/flutter_test.dart';
import 'package:mediapipe_face_mesh/mediapipe_face_mesh.dart';
import 'package:vita_sacra_app/services/seguimiento_ocular_service.dart';

void main() {
  group('Extracción de mirada desde iris', () {
    test('calcula el desplazamiento de iris relativo a ambos ojos', () {
      final landmarks = crearLandmarks();
      final miradaNeutra = extraerVectorMirada(landmarks)!;
      expect(miradaNeutra.dx, closeTo(0, 0.000001));
      expect(miradaNeutra.dy, closeTo(0, 0.000001));

      landmarks[468] = FaceMeshLandmark(x: 0.34, y: 0.51, z: 0);
      landmarks[473] = FaceMeshLandmark(x: 0.74, y: 0.51, z: 0);
      final mirada = extraerVectorMirada(landmarks)!;
      expect(mirada.dx, closeTo(0.2, 0.000001));
      expect(mirada.dy, closeTo(0.125, 0.000001));
    });

    test('rechaza mallas sin iris o geometría ocular degenerada', () {
      expect(
        extraerVectorMirada(
          List<FaceMeshLandmark>.filled(
            468,
            FaceMeshLandmark(x: 0.5, y: 0.5, z: 0),
          ),
        ),
        isNull,
      );
      final landmarks = crearLandmarks();
      landmarks[133] = landmarks[33];
      expect(extraerVectorMirada(landmarks), isNull);
      expect(extraerVectorMirada(crearLandmarks(apertura: 0.02)), isNull);
    });

    test('mapea la mirada respecto a la calibración y limita el puntero', () {
      expect(
        mapearVectorMiradaACoordenadaUsuario(
          const Offset(0, 0),
          const Offset(0, 0),
        ),
        const Offset(0.5, 0.5),
      );
      final derechaArriba = mapearVectorMiradaACoordenadaUsuario(
        const Offset(0.2, -0.2),
        const Offset(0, 0),
      )!;
      expect(derechaArriba.dx, closeTo(0.8, 0.000001));
      expect(derechaArriba.dy, closeTo(0.2, 0.000001));
      expect(
        mapearVectorMiradaACoordenadaUsuario(
          const Offset(1, 1),
          const Offset(0, 0),
        ),
        const Offset(0.98, 0.98),
      );
      expect(
        mapearVectorMiradaACoordenadaUsuario(null, const Offset(0, 0)),
        isNull,
      );
    });

    test(
      'estima apertura ocular para diferenciar ojos abiertos y cerrados',
      () {
        final abiertos = extraerAperturaOcular(crearLandmarks(apertura: 0.08))!;
        final cerrados = extraerAperturaOcular(crearLandmarks(apertura: 0.02))!;
        expect(abiertos.dx, greaterThan(0.65));
        expect(abiertos.dy, greaterThan(0.65));
        expect(cerrados.dx, lessThan(0.25));
        expect(cerrados.dy, lessThan(0.25));
      },
    );

    test('suaviza vibración pequeña y sigue movimientos intencionales', () {
      const anterior = Offset(0.5, 0.5);
      final vibracion = suavizarPosicionMirada(
        anterior,
        const Offset(0.51, 0.49),
      );
      final movimiento = suavizarPosicionMirada(
        anterior,
        const Offset(0.8, 0.8),
      );

      expect(vibracion.dx, greaterThan(0.5));
      expect(vibracion.dx, lessThan(0.51));
      expect(movimiento.dx, greaterThan(0.69));
      expect(movimiento.dy, greaterThan(0.69));
    });
  });

  group('ReconocedorGestosSeguimiento', () {
    late ReconocedorGestosSeguimiento reconocedor;
    late DateTime ahora;

    setUp(() {
      reconocedor = ReconocedorGestosSeguimiento();
      ahora = DateTime(2026, 11, 30);
    });

    List<GestoSeguimiento> muestra({
      double pitch = 0,
      double yaw = 0,
      double ojoIzquierdo = 0.9,
      double ojoDerecho = 0.9,
      double x = 0.5,
      double y = 0.5,
      int milisegundos = 40,
    }) {
      ahora = ahora.add(Duration(milliseconds: milisegundos));
      return reconocedor.agregarMuestra(
        ahora: ahora,
        pitch: pitch,
        yaw: yaw,
        ojoIzquierdoAbierto: ojoIzquierdo,
        ojoDerechoAbierto: ojoDerecho,
        miradaX: x,
        miradaY: y,
      );
    }

    void calibrar() {
      for (var i = 0; i < 12; i++) {
        muestra();
      }
      expect(reconocedor.calibrado, isTrue);
    }

    List<GestoSeguimiento> cerrarYReabrir() {
      muestra(ojoIzquierdo: 0.1, ojoDerecho: 0.1, milisegundos: 100);
      return muestra();
    }

    test('calibración no emite gestos y exige estabilidad neutral', () {
      for (var i = 0; i < 11; i++) {
        expect(muestra(ojoIzquierdo: 0.1, ojoDerecho: 0.1), isEmpty);
        expect(reconocedor.calibrado, isFalse);
      }
      muestra();
      expect(reconocedor.calibrado, isFalse);
      for (var i = 0; i < 12; i++) {
        muestra();
      }
      expect(reconocedor.calibrado, isTrue);
    });

    test('calibración requiere una mirada estable con iris detectados', () {
      for (var i = 0; i < 12; i++) {
        muestra(x: i.isEven ? 0.1 : 0.4);
      }
      expect(reconocedor.calibrado, isFalse);

      for (var i = 0; i < 12; i++) {
        muestra(x: 0.2, y: -0.1);
      }
      expect(reconocedor.calibrado, isTrue);
      expect(reconocedor.miradaNeutra!.dx, closeTo(0.2, 0.000001));
      expect(reconocedor.miradaNeutra!.dy, closeTo(-0.1, 0.000001));

      reconocedor.reiniciar();
      for (var i = 0; i < 12; i++) {
        ahora = ahora.add(const Duration(milliseconds: 40));
        reconocedor.agregarMuestra(
          ahora: ahora,
          pitch: 0,
          yaw: 0,
          ojoIzquierdoAbierto: 0.9,
          ojoDerechoAbierto: 0.9,
          miradaX: null,
          miradaY: null,
        );
      }
      expect(reconocedor.calibrado, isFalse);
    });

    test('dos parpadeos completos dentro de la ventana seleccionan', () {
      calibrar();
      for (var i = 0; i < 5; i++) {
        muestra();
      }
      expect(cerrarYReabrir(), isEmpty);
      expect(cerrarYReabrir(), [GestoSeguimiento.dobleParpadeo]);
    });

    test('un cierre de un solo ojo no genera una selección', () {
      calibrar();
      for (var i = 0; i < 5; i++) {
        muestra();
      }
      muestra(ojoIzquierdo: 0.1, ojoDerecho: 0.9, milisegundos: 100);
      muestra();
      muestra(ojoIzquierdo: 0.1, ojoDerecho: 0.9, milisegundos: 100);
      muestra();
      expect(muestra(), isEmpty);
    });

    test(
      'perder el rostro no completa una secuencia de parpadeo interrumpida',
      () {
        calibrar();
        for (var i = 0; i < 5; i++) {
          muestra();
        }
        expect(cerrarYReabrir(), isEmpty);
        ahora = ahora.add(const Duration(milliseconds: 100));
        expect(
          reconocedor.agregarMuestra(
            ahora: ahora,
            pitch: null,
            yaw: null,
            ojoIzquierdoAbierto: 0.9,
            ojoDerechoAbierto: 0.9,
            miradaX: null,
            miradaY: null,
          ),
          isEmpty,
        );
        for (var i = 0; i < 5; i++) {
          muestra();
        }
        expect(cerrarYReabrir(), isEmpty);
      },
    );

    test('asentir requiere movimiento deliberado y regreso a neutral', () {
      calibrar();
      for (var i = 0; i < 5; i++) {
        muestra();
      }
      muestra(pitch: 18);
      muestra(pitch: 18);
      muestra(pitch: 18);
      muestra();
      for (var i = 0; i < 2; i++) {
        muestra();
      }
      final gestos = <GestoSeguimiento>[];
      for (var i = 0; i < 5; i++) {
        ahora = ahora.add(const Duration(milliseconds: 40));
        gestos.addAll(
          reconocedor.agregarMuestra(
            ahora: ahora,
            pitch: 0,
            yaw: 0,
            ojoIzquierdoAbierto: 0.9,
            ojoDerechoAbierto: 0.9,
            miradaX: 0,
            miradaY: 0,
          ),
        );
      }
      expect(gestos, [GestoSeguimiento.asentimiento]);
    });

    test('negar requiere oscilación de cabeza y regreso neutral', () {
      calibrar();
      for (var i = 0; i < 5; i++) {
        muestra();
      }
      muestra(yaw: 20);
      muestra(yaw: 20);
      muestra(yaw: -20);
      muestra(yaw: -20);
      final gestos = <GestoSeguimiento>[];
      for (var i = 0; i < 5; i++) {
        ahora = ahora.add(const Duration(milliseconds: 40));
        gestos.addAll(
          reconocedor.agregarMuestra(
            ahora: ahora,
            pitch: 0,
            yaw: 0,
            ojoIzquierdoAbierto: 0.9,
            ojoDerechoAbierto: 0.9,
            miradaX: 0,
            miradaY: 0,
          ),
        );
      }
      expect(gestos, [GestoSeguimiento.negacion]);
    });

    test('el objetivo cambia solo tras seis muestras estables', () {
      calibrar();
      for (var i = 0; i < 5; i++) {
        muestra(x: -0.3);
        expect(reconocedor.objetivoEmitido, isNull);
      }
      muestra(x: -0.3);
      expect(reconocedor.objetivoEmitido, DireccionObjetivo.izquierda);
      muestra();
      expect(reconocedor.objetivoEmitido, isNull);
    });

    test('el enfriamiento descarta gestos repetidos y no los retrasa', () {
      calibrar();
      for (var i = 0; i < 5; i++) {
        muestra();
      }

      List<GestoSeguimiento> asentir() {
        final gestos = <GestoSeguimiento>[];
        for (var i = 0; i < 3; i++) {
          gestos.addAll(muestra(pitch: 18));
        }
        for (var i = 0; i < 5; i++) {
          gestos.addAll(muestra());
        }
        return gestos;
      }

      expect(asentir(), [GestoSeguimiento.asentimiento]);
      expect(asentir(), isEmpty);
      for (var i = 0; i < 20; i++) {
        expect(muestra(), isEmpty);
      }
    });
  });
}

List<FaceMeshLandmark> crearLandmarks({double apertura = 0.08}) {
  final landmarks = List<FaceMeshLandmark>.filled(
    478,
    FaceMeshLandmark(x: 0.5, y: 0.5, z: 0),
  );
  void punto(int indice, double x, double y) {
    landmarks[indice] = FaceMeshLandmark(x: x, y: y, z: 0);
  }

  punto(33, 0.2, 0.5);
  punto(133, 0.4, 0.5);
  punto(159, 0.3, 0.5 - apertura / 2);
  punto(145, 0.3, 0.5 + apertura / 2);
  punto(158, 0.25, 0.5 - apertura / 2);
  punto(153, 0.25, 0.5 + apertura / 2);
  punto(468, 0.3, 0.5);

  punto(263, 0.6, 0.5);
  punto(362, 0.8, 0.5);
  punto(386, 0.7, 0.5 - apertura / 2);
  punto(374, 0.7, 0.5 + apertura / 2);
  punto(385, 0.75, 0.5 - apertura / 2);
  punto(380, 0.75, 0.5 + apertura / 2);
  punto(473, 0.7, 0.5);
  return landmarks;
}
