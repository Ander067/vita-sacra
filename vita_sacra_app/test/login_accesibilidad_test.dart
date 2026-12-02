import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vita_sacra_app/views/login_view.dart';

void main() {
  testWidgets('la ayuda accesible se abre y cierra sin comprimir el panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: LoginView()));
    await tester.pumpAndSettle();
    tester.takeException();

    final opciones = find.text('Opciones de accesibilidad');
    await tester.ensureVisible(opciones);
    await tester.tap(opciones);
    await tester.pumpAndSettle();

    expect(find.text('Comandos y dictado por voz'), findsOneWidget);
    expect(find.text('Controles de cámara por gesto'), findsOneWidget);
    expect(find.text('Cómo usar estas ayudas'), findsOneWidget);
    final voiceTile = find.ancestor(
      of: find.text('Comandos y dictado por voz'),
      matching: find.byType(SwitchListTile),
    );
    expect(tester.getSize(voiceTile).width, greaterThan(250));
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Cómo usar estas ayudas'));
    await tester.tap(find.text('Cómo usar estas ayudas'));
    await tester.pumpAndSettle();

    expect(find.text('Ayudas de accesibilidad'), findsOneWidget);
    expect(find.text('Seguimiento por gestos'), findsOneWidget);
    expect(
      find.textContaining('dirección estimada mediante los iris'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();

    expect(find.text('Ayudas de accesibilidad'), findsNothing);
    expect(find.text('Cómo usar estas ayudas'), findsOneWidget);
  });
}
