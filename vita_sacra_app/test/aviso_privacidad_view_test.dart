import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vita_sacra_app/views/aviso_privacidad_view.dart';

void main() {
  testWidgets('muestra el resumen de privacidad en una página desplazable', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AvisoPrivacidadView()));

    expect(find.text('Privacidad y protección de datos'), findsOneWidget);
    expect(find.text('1. Datos que se usan'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('3. Qué puede ver otra gente'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('3. Qué puede ver otra gente'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('4. Cámara, micrófono y biometría'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('la app no guarda ni envía las imágenes'),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('6. Conexiones y servicios externos'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Antes de enviar datos reales'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('8. Controles y solicitudes'),
      400,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('8. Controles y solicitudes'), findsOneWidget);
    expect(
      find.textContaining('La app no automatiza esa solicitud'),
      findsOneWidget,
    );
    expect(find.textContaining('No hay una opción móvil'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Contacto y revisión'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Contacto y revisión'), findsOneWidget);
  });
}
