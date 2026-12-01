import sys
import unittest
from pathlib import Path
from types import SimpleNamespace


sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from routers import recursos


class _Resultado:
    def __init__(self, filas):
        self._filas = filas

    def mappings(self):
        return self

    def all(self):
        return self._filas


class _DbModelos:
    def __init__(self, filas):
        self.filas = filas
        self.consultas = []
        self.parametros = []

    def execute(self, consulta, parametros=None):
        self.consultas.append(str(consulta).lower())
        self.parametros.append(parametros)
        return _Resultado(self.filas)


class BibliotecaModelos3DPruebas(unittest.TestCase):
    def test_modelo_aprobado_sin_publicacion_aparece_en_catalogo(self):
        db = _DbModelos(
            [
                {
                    "id_recurso": 12,
                    "tipo": "modelo_3d",
                    "mime": "model/gltf-binary",
                    "titulo": "Modelo anatómico",
                    "licencia": "CC BY 4.0",
                    "procedencia": "Catálogo",
                    "organo": "corazon",
                    "descripcion_modelo": "Modelo educativo.",
                    "miniatura_url": "Recursos/uploads/modelos_anatomicos/"
                    + ("a" * 40)
                    + ".jpg",
                    "fuente_nombre": "Fuente",
                    "fuente_url": "https://example.test/fuente",
                    "autor_atribucion": "Autora",
                    "licencia_url": "https://example.test/licencia",
                    "id_blog": None,
                    "titulo_publicacion": None,
                    "categoria": None,
                    "fecha_publicacion": None,
                    "ruta_archivo": "Recursos/uploads/modelos_anatomicos/"
                    + ("b" * 40)
                    + ".glb",
                }
            ]
        )
        request = SimpleNamespace(
            url_for=lambda nombre, **valores: (
                f"https://example.test/{nombre}/{valores['recurso_id']}.glb"
            )
        )

        modelos = recursos.consultar_modelos_3d_publicos(
            request=request,
            db=db,
        )

        self.assertEqual(len(modelos), 1)
        self.assertIsNone(modelos[0]["id_blog"])
        self.assertEqual(
            modelos[0]["url"],
            "https://example.test/servir_modelo_3d_publico/12.glb",
        )
        consulta = db.consultas[0]
        self.assertIn("from recursos r", consulta)
        self.assertIn("left join bloques_version b", consulta)
        self.assertIn("left join blog_publico bp", consulta)
        self.assertIn("r.estatus = 'aprobado'", consulta)
        self.assertEqual(db.parametros[0]["blog_id"], None)

    def test_biblioteca_de_publicacion_conserva_el_filtro_por_articulo(self):
        db = _DbModelos([])
        request = SimpleNamespace(url_for=lambda *args, **kwargs: "")

        modelos = recursos.consultar_modelos_3d_publicos(
            request=request,
            blog_id=7,
            db=db,
        )

        self.assertEqual(modelos, [])
        self.assertEqual(db.parametros[0]["blog_id"], 7)
        self.assertIn("or bp.id_blog = :blog_id", db.consultas[0])


if __name__ == "__main__":
    unittest.main()
