import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vita_sacra_app/widgets/comentario_card.dart';

void main() {
  Widget construirTarjeta(Map<String, dynamic> comentario) {
    return MaterialApp(
      home: Scaffold(
        body: ComentarioCard(comentario: comentario, mostrarOpciones: false),
      ),
    );
  }

  testWidgets('Muestra el icono existente cuando el autor no tiene foto', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      construirTarjeta({
        'id_com': 1,
        'autor': 'Alba',
        'comentario': 'Hola',
        'fecha': '2026-01-01T10:00:00',
      }),
    );

    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.bySemanticsLabel('Foto de perfil de Alba'), findsOneWidget);
  });

  testWidgets('Carga la foto desde la ruta de perfil devuelta por la API', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      construirTarjeta({
        'id_com': 1,
        'autor': 'Alba',
        'comentario': 'Hola',
        'fecha': '2026-01-01T10:00:00',
        'foto_perfil_url':
            '/usuarios/fotos/0123456789abcdef0123456789abcdef.jpg',
      }),
    );

    final Image imagen = tester.widget(find.byType(Image));
    expect(
      (imagen.image as NetworkImage).url,
      'http://127.0.0.1:8000/usuarios/fotos/'
      '0123456789abcdef0123456789abcdef.jpg',
    );
    expect(find.bySemanticsLabel('Foto de perfil de Alba'), findsOneWidget);
  });
}
