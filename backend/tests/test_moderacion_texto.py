import sys
import types
import unittest
from pathlib import Path


sys.path.insert(
    0,
    str(Path(__file__).resolve().parents[1])
)


detoxify_falso = types.ModuleType("detoxify")


class _DetoxifyFalso:
    puntaje = 0.0

    def __init__(self, *argumentos, **opciones):
        pass

    def predict(self, texto):
        return {"toxicity": self.puntaje}


detoxify_falso.Detoxify = _DetoxifyFalso
sys.modules.setdefault("detoxify", detoxify_falso)


from fastapi import HTTPException
from pydantic import ValidationError

import routers.moderacion as moderacion_reportes
import routers.moderacion_texto as moderacion


class _DbSinReglas:
    def execute(self, consulta):
        return _FilasSinReglas()


class _DbConTerminoMarcar:
    def __init__(self, expresion="palabra ofensiva"):
        self.expresion = expresion

    def execute(self, consulta):
        return _FilasConTermino(self.expresion)


class _FilasSinReglas:
    def mappings(self):
        return self

    def all(self):
        return []


class _FilasConTermino:
    def __init__(self, expresion):
        self.expresion = expresion

    def mappings(self):
        return self

    def all(self):
        return [{"expresion": self.expresion, "accion": "marcar"}]


class ModeracionTextoPruebas(unittest.TestCase):
    def setUp(self):
        moderacion._modelo_detoxify = None

    def test_respuestas_simuladas_de_baja_toxicidad_son_aceptadas(self):
        db = _DbSinReglas()

        for texto in ("palabraprueba", "Alguien mas en 1980", "hola"):
            modelo = _DetoxifyFalso()
            modelo.puntaje = 0.10
            moderacion._modelo_detoxify = modelo

            resultado = moderacion.evaluar_texto(db, texto)
            self.assertEqual(resultado.decision, "aceptado")
            self.assertEqual(resultado.resultado, "limpio")

    def test_contenido_toxico_alto_se_mantiene_pendiente(self):
        modelo = _DetoxifyFalso()
        modelo.puntaje = 0.95
        moderacion._modelo_detoxify = modelo

        resultado = moderacion.evaluar_texto(
            _DbSinReglas(),
            "eres una persona despreciable"
        )

        self.assertEqual(resultado.decision, "pendiente")
        self.assertEqual(resultado.resultado, "bloqueado")

    def test_contenido_medio_se_mantiene_para_revision(self):
        modelo = _DetoxifyFalso()
        modelo.puntaje = 0.60
        moderacion._modelo_detoxify = modelo

        resultado = moderacion.evaluar_texto(
            _DbSinReglas(),
            "esto es ofensivo"
        )

        self.assertEqual(resultado.decision, "pendiente")
        self.assertEqual(resultado.resultado, "marcado")

    def test_puntajes_simulados_por_debajo_del_umbral_son_limpios(self):
        matriz = (
            ("palabraprueba", 0.10),
            ("Alguien mas en 1980", 0.20),
            ("hola", 0.05),
        )

        for texto, puntaje in matriz:
            modelo = _DetoxifyFalso()
            modelo.puntaje = puntaje
            moderacion._modelo_detoxify = modelo

            resultado = moderacion.evaluar_texto(_DbSinReglas(), texto)
            self.assertEqual(resultado.decision, "aceptado")
            self.assertEqual(resultado.resultado, "limpio")

    def test_regla_activa_tiene_prioridad_sobre_texto_benigno(self):
        moderacion._modelo_detoxify = _DetoxifyFalso()

        resultado = moderacion.evaluar_texto(
            _DbConTerminoMarcar("palabra ofensiva"),
            "hola palabra ofensiva"
        )

        self.assertEqual(resultado.decision, "pendiente")
        self.assertEqual(resultado.resultado, "marcado")

    def test_reporte_acepta_exactamente_un_objetivo(self):
        publicacion = moderacion_reportes.ReporteRegistro(
            blog_id=12,
            motivo="Contenido incorrecto"
        )
        comentario = moderacion_reportes.ReporteRegistro(
            com_id=34,
            motivo="Comentario inapropiado"
        )

        self.assertEqual(publicacion.blog_id, 12)
        self.assertIsNone(publicacion.com_id)
        self.assertEqual(comentario.com_id, 34)
        self.assertIsNone(comentario.blog_id)

        for destino in (
            {"blog_id": 12, "com_id": 34},
            {},
        ):
            with self.subTest(destino=destino):
                with self.assertRaises(ValidationError):
                    moderacion_reportes.ReporteRegistro(
                        motivo="Motivo válido",
                        **destino
                    )

    def test_fallo_tecnico_no_expone_detalles_del_modelo(self):
        detalle = moderacion.detalle_error_tecnico()

        self.assertIn("pendiente por seguridad", detalle)
        self.assertNotIn("traceback", detalle.lower())

    def test_clave_no_configurada_retorna_503_sin_exponer_clave(self):
        import os

        anterior = os.environ.pop("MODERACION_API_KEY", None)
        try:
            with self.assertRaises(HTTPException) as contexto:
                moderacion._validar_clave_interna("valor-cualquiera")
            self.assertEqual(contexto.exception.status_code, 503)
        finally:
            if anterior is not None:
                os.environ["MODERACION_API_KEY"] = anterior


if __name__ == "__main__":
    unittest.main()
