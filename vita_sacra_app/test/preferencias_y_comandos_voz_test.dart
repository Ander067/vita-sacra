import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vita_sacra_app/main.dart';
import 'package:vita_sacra_app/services/comandos_voz.dart';

void main() {
  group('AnalizadorComandosVoz', () {
    test('reconoce apartados, campos y dictado explícito', () {
      expect(
        AnalizadorComandosVoz.analizar('Ir a categorías').destino,
        'categorias',
      );
      expect(
        AnalizadorComandosVoz.analizar('apartado configuración').destino,
        'configuracion',
      );
      expect(
        AnalizadorComandosVoz.analizar('campo contraseña').destino,
        'contrasena',
      );
      expect(
        AnalizadorComandosVoz.analizar('dictar').tipo,
        TipoComandoVoz.iniciarDictado,
      );
      expect(
        AnalizadorComandosVoz.analizar('redactar').tipo,
        TipoComandoVoz.iniciarDictado,
      );
    });

    test('reconoce el vocabulario de comandos con acción segura', () {
      expect(
        AnalizadorComandosVoz.analizar('seleccionar').tipo,
        TipoComandoVoz.activarModoComandos,
      );
      expect(
        AnalizadorComandosVoz.analizar('salir').tipo,
        TipoComandoVoz.salirCampo,
      );
      expect(
        AnalizadorComandosVoz.analizar('no').tipo,
        TipoComandoVoz.salirCampo,
      );
      expect(
        AnalizadorComandosVoz.analizar('borrar').tipo,
        TipoComandoVoz.borrarUno,
      );
      expect(
        AnalizadorComandosVoz.analizar('borrar todo').tipo,
        TipoComandoVoz.borrarTodo,
      );
      expect(
        AnalizadorComandosVoz.analizar('desplazar hacia arriba').tipo,
        TipoComandoVoz.desplazarArriba,
      );
      expect(
        AnalizadorComandosVoz.analizar('desplazar hacia abajo').tipo,
        TipoComandoVoz.desplazarAbajo,
      );
    });

    test('detener y cancelar no se interpretan como contenido dictado', () {
      expect(
        AnalizadorComandosVoz.analizar('detener dictado').tipo,
        TipoComandoVoz.detener,
      );
      expect(
        AnalizadorComandosVoz.analizar('cancelar').tipo,
        TipoComandoVoz.cancelar,
      );
      expect(
        AnalizadorComandosVoz.analizar('frase sin comando').tipo,
        TipoComandoVoz.desconocido,
      );
    });
  });

  test('evita programar varios reinicios para una sola escucha', () {
    final guardia = GuardiaReinicioVoz();

    expect(guardia.programar(), isTrue);
    expect(guardia.programar(), isFalse);
    guardia.confirmarEscucha();
    expect(guardia.programar(), isTrue);
    guardia.cancelar();
    expect(guardia.programar(), isTrue);
  });

  testWidgets('las preferencias de accesibilidad se aíslan por cuenta', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferencias = await SharedPreferences.getInstance();
    await tester.pumpWidget(VitaSacraApp(preferencias: preferencias));

    final context = tester.element(find.text('Preparando Vita Sacra...'));
    final app = VitaSacraApp.of(context)!;

    await app.cambiarUsuarioPreferencias('ana@example.test');
    await app.cambiarComandosVoz(true);
    await app.cambiarGestosHabilitados(true);
    await app.cambiarLecturaVoz(true);
    await app.cambiarTema(ThemeMode.dark);
    await app.cambiarTamanoTexto(1.35);
    await app.cambiarAltoContraste(true);
    await app.cambiarTemaDaltonico(true);

    await app.cambiarUsuarioPreferencias(null);
    expect(app.comandosVozHabilitados, isFalse);
    expect(app.gestosHabilitados, isFalse);
    expect(app.lecturaVoz, isFalse);

    await app.cambiarComandosVoz(true);
    await app.cambiarUsuarioPreferencias('luis@example.test');
    expect(app.comandosVozHabilitados, isTrue);
    expect(app.gestosHabilitados, isFalse);

    await app.cambiarUsuarioPreferencias('ana@example.test');
    expect(app.comandosVozHabilitados, isTrue);
    expect(app.gestosHabilitados, isTrue);
    expect(app.lecturaVoz, isTrue);
    expect(app.temaActual, ThemeMode.dark);
    expect(app.factorTexto, 1.35);
    expect(app.altoContraste, isTrue);
    expect(app.temaDaltonico, isTrue);

    await app.cambiarUsuarioPreferencias(null);
    await app.cambiarComandosVoz(false);
    await app.cambiarUsuarioPreferencias('ana@example.test');
    expect(app.comandosVozHabilitados, isTrue);
  });

  testWidgets('las preferencias parciales no heredan datos del invitado', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferencias = await SharedPreferences.getInstance();
    await tester.pumpWidget(VitaSacraApp(preferencias: preferencias));

    final context = tester.element(find.text('Preparando Vita Sacra...'));
    final app = VitaSacraApp.of(context)!;
    await app.cambiarUsuarioPreferencias('ana@example.test');

    final claveGestos = preferencias.getKeys().singleWhere(
      (clave) => clave.startsWith('vita_sacra_gestos_'),
    );
    final sufijoUsuario = claveGestos.substring('vita_sacra_gestos'.length);
    for (final clave
        in preferencias
            .getKeys()
            .where(
              (clave) => clave.endsWith(sufijoUsuario) && clave != claveGestos,
            )
            .toList()) {
      await preferencias.remove(clave);
    }
    await preferencias.setBool(claveGestos, true);

    await app.cambiarUsuarioPreferencias(null);
    await app.cambiarTemaDaltonico(true);
    await app.cambiarComandosVoz(true);
    await app.cambiarUsuarioPreferencias('ana@example.test');

    expect(app.gestosHabilitados, isTrue);
    expect(app.temaDaltonico, isFalse);
    expect(app.comandosVozHabilitados, isFalse);
  });

  testWidgets('el tamaño de texto se actualiza al instante y valida el valor', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'vita_sacra_tamano_texto': 1.24});
    final preferencias = await SharedPreferences.getInstance();
    await tester.pumpWidget(VitaSacraApp(preferencias: preferencias));

    final context = tester.element(find.text('Preparando Vita Sacra...'));
    final app = VitaSacraApp.of(context)!;
    expect(app.factorTexto, 1.0);

    final Future<void> cambio = app.cambiarTamanoTexto(1.35);
    expect(app.factorTexto, 1.35);
    await cambio;
    await tester.pump();

    final contextoTexto = tester.element(find.text('Preparando Vita Sacra...'));
    expect(MediaQuery.textScalerOf(contextoTexto).scale(10), 13.5);
    expect(preferencias.getDouble('vita_sacra_tamano_texto'), 1.35);
    await expectLater(app.cambiarTamanoTexto(1.2), throwsArgumentError);
    expect(app.factorTexto, 1.35);
  });
}
