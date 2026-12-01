import 'package:flutter_test/flutter_test.dart';
import 'package:vita_sacra_app/views/anatomia_3d_view.dart';

void main() {
  test('un modelo aprobado puede no tener publicación asociada', () {
    final ModeloAnatomico modelo = ModeloAnatomico.fromJson({
      'id_recurso': 12,
      'id_blog': null,
      'titulo': 'Modelo anatómico',
      'url': 'https://example.test/model.glb',
      'titulo_publicacion': null,
      'categoria': null,
    });

    expect(modelo.idRecurso, 12);
    expect(modelo.idBlog, isNull);
    expect(modelo.tituloPublicacion, isEmpty);
    expect(modelo.categoria, isEmpty);
  });
}
