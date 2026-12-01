import sys
import unittest
from pathlib import Path


sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from routers import comentarios


class _Resultado:
    def __init__(self, *, first=None, lastrowid=None, mapped=None):
        self._first = first
        self.lastrowid = lastrowid
        self._mapped = mapped

    def first(self):
        return self._mapped if self._mapped is not None else self._first

    def mappings(self):
        return self

    def all(self):
        return []

class _BasePrueba:
    def __init__(self):
        self.consultas = []
        self.confirmado = False

    def commit(self):
        self.confirmado = True

    def rollback(self):
        self.confirmado = False


class _DbComentario(_BasePrueba):
    def execute(self, consulta, parametros=None):
        sql = str(consulta).lower()
        self.consultas.append(sql)
        if "select id_blog" in sql:
            return _Resultado(first=(7,))
        if "insert into comentarios" in sql:
            return _Resultado(lastrowid=12)
        raise AssertionError(f"Consulta no esperada: {sql}")


class _DbSticker(_BasePrueba):
    def execute(self, consulta, parametros=None):
        sql = str(consulta).lower()
        self.consultas.append(sql)
        if "select id_blog" in sql:
            return _Resultado(first=(7,))
        if "select" in sql and "from recursos" in sql:
            return _Resultado(
                mapped={
                    "id_recurso": 5,
                    "tipo": "sticker",
                    "url": "https://example.test/sticker.webp",
                    "licencia": "CC0",
                    "procedencia": "Catálogo",
                }
            )
        if "insert into comentarios" in sql:
            return _Resultado(lastrowid=12)
        if "insert into comentario_recursos" in sql:
            return _Resultado()
        raise AssertionError(f"Consulta no esperada: {sql}")


class _ResultadoFilas:
    def __init__(self, filas):
        self.filas = filas

    def mappings(self):
        return self

    def all(self):
        return self.filas


class _DbConsultaComentarios:
    def execute(self, consulta, parametros=None):
        sql = str(consulta).lower()
        if "select id_blog" in sql:
            return _Resultado(first=(7,))
        if "from comentarios c" in sql:
            fila = {
                "id_com": 12,
                "comentario": "Hola",
                "fecha": "2026-01-01 10:00:00",
                "com_padre_id": None,
                "autor": "Alba",
            }
            if "u.foto_perfil_url" in sql:
                fila["foto_perfil_url"] = (
                    "/usuarios/fotos/"
                    "0123456789abcdef0123456789abcdef.jpg"
                )
            return _ResultadoFilas([fila])
        if "from comentario_recursos cr" in sql:
            return _ResultadoFilas([])
        raise AssertionError(f"Consulta no esperada: {sql}")


class ComentariosPublicacionInmediataPruebas(unittest.IsolatedAsyncioTestCase):
    def test_comentarios_publicos_incluyen_ruta_de_foto_del_autor(self):
        respuesta = comentarios.consultar_comentarios(
            id_blog=7,
            db=_DbConsultaComentarios(),
        )

        self.assertEqual(
            respuesta[0]["foto_perfil_url"],
            "/usuarios/fotos/0123456789abcdef0123456789abcdef.jpg",
        )
        self.assertEqual(respuesta[0]["adjuntos"], [])

    def test_comentario_de_texto_se_publica_sin_evaluacion_automatica(self):
        db = _DbComentario()

        respuesta = comentarios.registrar_comentario(
            comentarios.ComentarioRegistro(blog_id=7, comentario="Hola"),
            usuario={"id_usr": 3},
            db=db,
        )

        self.assertEqual(respuesta["estatus"], 1)
        self.assertTrue(db.confirmado)
        self.assertEqual(len(db.consultas), 2)
        self.assertIn("insert into comentarios", db.consultas[-1])

    async def test_comentario_con_sticker_aprobado_se_publica_inmediatamente(self):
        db = _DbSticker()

        respuesta = await comentarios.registrar_comentario_multimedia(
            blog_id=7,
            comentario="Hola",
            com_padre_id=None,
            recurso_catalogo_id=5,
            archivo=None,
            usuario={"id_usr": 3},
            db=db,
        )

        self.assertEqual(respuesta["estatus"], 1)
        self.assertEqual(respuesta["id_recurso_catalogo"], 5)
        self.assertTrue(db.confirmado)
        self.assertTrue(
            any("insert into comentario_recursos" in sql for sql in db.consultas)
        )


if __name__ == "__main__":
    unittest.main()
