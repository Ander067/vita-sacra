<?php

require_once __DIR__ . '/../Conexiones/auth.php';
require_once __DIR__ . '/../Conexiones/conexion.php';

requiereRol($mysqli, 'administrador');

function escaparGestionReportes($valor): string
{
    return htmlspecialchars(
        (string)$valor,
        ENT_QUOTES | ENT_SUBSTITUTE,
        'UTF-8'
    );
}

function redirigirGestionReportes(): void
{
    header(
        'Location: ' . RUTA_WEB . '/Funciones/gestionar_reportes.php',
        true,
        303
    );
    exit;
}

$administradorId = (int)$_SESSION['id_usr'];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!verificarCSRF($_POST['csrf_token'] ?? '')) {
        $_SESSION['flash_gestion_reportes'] = [
            'tipo' => 'error',
            'mensaje' => 'La solicitud venció. Actualiza la página e inténtalo nuevamente.'
        ];

        redirigirGestionReportes();
    }

    $accionRecibida = $_POST['accion'] ?? '';
    $accion = is_string($accionRecibida) ? $accionRecibida : '';

    $idRecibido = $_POST['id_reporte'] ?? null;
    $idReporte = is_scalar($idRecibido)
        ? filter_var(
            $idRecibido,
            FILTER_VALIDATE_INT,
            ['options' => ['min_range' => 1]]
        )
        : false;

    $accionesPermitidas = ['resolver', 'descartar'];

    if (
        !in_array($accion, $accionesPermitidas, true)
        || $idReporte === false
    ) {
        $_SESSION['flash_gestion_reportes'] = [
            'tipo' => 'error',
            'mensaje' => 'La acción solicitada no es válida.'
        ];

        redirigirGestionReportes();
    }

    $resolucionRecibida = $_POST['resolucion'] ?? '';
    $resolucion = is_string($resolucionRecibida)
        ? trim($resolucionRecibida)
        : '';

    if (mb_strlen($resolucion, 'UTF-8') > 2000) {
        $_SESSION['flash_gestion_reportes'] = [
            'tipo' => 'error',
            'mensaje' => 'La resolución no puede superar los 2000 caracteres.'
        ];

        redirigirGestionReportes();
    }

    $mysqli->begin_transaction();

    try {
        $consultaReporte = $mysqli->prepare(
            "SELECT blog_id, estatus
             FROM reportes
             WHERE id_reporte = ?
             FOR UPDATE"
        );
        $consultaReporte->bind_param('i', $idReporte);
        $consultaReporte->execute();
        $reporte = $consultaReporte
            ->get_result()
            ->fetch_assoc();
        $consultaReporte->close();

        if (
            !$reporte
            || $reporte['blog_id'] === null
            || $reporte['estatus'] !== 'pendiente'
        ) {
            throw new DomainException(
                'El reporte de publicación ya no está pendiente o no se encontró.'
            );
        }

        $nuevoEstado = $accion === 'descartar'
            ? 'descartado'
            : 'resuelto';

        $mensajeExito = $accion === 'descartar'
            ? 'El reporte fue descartado.'
            : 'El reporte fue marcado como resuelto.';

        $actualizarReporte = $mysqli->prepare(
            "UPDATE reportes
             SET estatus = ?,
                 administrador_id = ?,
                 resolucion = ?
             WHERE id_reporte = ?
               AND estatus = 'pendiente'"
        );
        $actualizarReporte->bind_param(
            'sisi',
            $nuevoEstado,
            $administradorId,
            $resolucion,
            $idReporte
        );
        $actualizarReporte->execute();
        $reporteActualizado = $actualizarReporte->affected_rows === 1;
        $actualizarReporte->close();

        if (!$reporteActualizado) {
            throw new DomainException(
                'El reporte ya no está pendiente o no se encontró.'
            );
        }

        $mysqli->commit();

        $_SESSION['flash_gestion_reportes'] = [
            'tipo' => 'exito',
            'mensaje' => $mensajeExito
        ];
    } catch (DomainException $error) {
        $mysqli->rollback();

        $_SESSION['flash_gestion_reportes'] = [
            'tipo' => 'error',
            'mensaje' => $error->getMessage()
        ];
    } catch (Throwable $error) {
        $mysqli->rollback();

        error_log(
            'Vita Sacra: error al gestionar reporte, código '
            . $error->getCode()
        );

        $_SESSION['flash_gestion_reportes'] = [
            'tipo' => 'error',
            'mensaje' => 'No fue posible gestionar el reporte. Intenta nuevamente.'
        ];
    }

    redirigirGestionReportes();
}

$flash = $_SESSION['flash_gestion_reportes'] ?? null;
unset($_SESSION['flash_gestion_reportes']);

$consultaReportes = $mysqli->prepare(
    "SELECT
        r.id_reporte,
        r.blog_id,
        r.motivo,
        r.fecha,
        b.titulo AS titulo_publicacion
     FROM reportes r
     LEFT JOIN blog b
        ON b.id_blog = r.blog_id
     WHERE r.estatus = 'pendiente'
       AND r.blog_id IS NOT NULL
       AND r.com_id IS NULL
     ORDER BY r.fecha DESC, r.id_reporte DESC
     LIMIT 100"
);

$consultaReportes->execute();
$reportes = $consultaReportes
    ->get_result()
    ->fetch_all(MYSQLI_ASSOC);
$consultaReportes->close();

$csrf = generarCSRF();

require_once __DIR__ . '/componentes/cabecera.php';

?>

<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta
        name="description"
        content="Gestiona los reportes de contenido enviados a Vita Sacra."
    >
    <title>Gestión de reportes | Vita Sacra</title>
    <link
        rel="stylesheet"
        href="<?php echo escaparGestionReportes(RUTA_WEB); ?>/Recursos/Estilos/styles.css"
    >
</head>
<body>
    <?php
    vitaSacraRenderCabecera(
        'Administración',
        'administrador',
        'reportes',
        $csrf
    );
    ?>

    <main class="contenedor-admin">
        <section class="presentacion-admin">
            <div>
                <h1>Reportes de la comunidad</h1>
                <p>
                    Revisa reportes de publicaciones. Los reportes de
                    comentarios se integran en la moderación de comentarios.
                </p>
            </div>
            <span class="insignia-admin">
                <?php echo count($reportes); ?> pendientes
            </span>
        </section>

        <?php if (is_array($flash)): ?>
            <div
                class="<?php echo ($flash['tipo'] ?? '') === 'exito' ? 'mensaje-exito' : 'mensaje-error'; ?>"
                role="status"
            >
                <?php echo escaparGestionReportes($flash['mensaje'] ?? ''); ?>
            </div>
        <?php endif; ?>

        <section class="seccion-admin">
            <?php if ($reportes === []): ?>
                <div class="tarjeta-actividad">
                    <h2>No hay reportes pendientes</h2>
                    <p>La bandeja de reportes está al día.</p>
                </div>
            <?php else: ?>
                <div class="actividad-admin">
                    <?php foreach ($reportes as $reporte): ?>
                        <?php
                        $idBlogDestino = (int)$reporte['blog_id'];
                        $tituloDestino = $reporte['titulo_publicacion']
                            ?? 'Publicación no disponible';
                        $idReporteVista = (int)$reporte['id_reporte'];
                        ?>
                        <article class="tarjeta-actividad">
                            <p>
                                <span class="estado estado-pendiente">
                                    Pendiente
                                </span>
                                <span class="etiqueta">
                                    Publicación
                                </span>
                            </p>

                            <h2>
                                <?php
                                echo escaparGestionReportes($tituloDestino);
                                ?>
                            </h2>

                            <p>
                                Reporte recibido ·
                                <?php
                                $marcaTiempo = strtotime($reporte['fecha']);
                                echo $marcaTiempo === false
                                    ? 'Fecha no disponible'
                                    : escaparGestionReportes(
                                        date('d/m/Y H:i', $marcaTiempo)
                                    );
                                ?>
                            </p>

                            <h3>Motivo del reporte</h3>
                            <p>
                                <?php
                                echo nl2br(
                                    escaparGestionReportes(
                                        $reporte['motivo']
                                    )
                                );
                                ?>
                            </p>

                            <?php if ($idBlogDestino > 0): ?>
                                <p>
                                    <a
                                        href="<?php echo escaparGestionReportes(RUTA_WEB); ?>/Funciones/ver_publicacion.php?id=<?php echo $idBlogDestino; ?>"
                                    >
                                        Ver publicación
                                    </a>
                                    ·
                                        <a
                                            href="<?php echo escaparGestionReportes(RUTA_WEB); ?>/Funciones/gestionar_publicaciones.php"
                                        >
                                            Abrir gestión de publicaciones
                                        </a>
                                </p>
                            <?php endif; ?>

                            <div class="enlaces">
                                <form method="POST">
                                    <input
                                        type="hidden"
                                        name="csrf_token"
                                        value="<?php echo escaparGestionReportes($csrf); ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="id_reporte"
                                        value="<?php echo $idReporteVista; ?>"
                                    >

                                    <label for="resolucion-<?php echo $idReporteVista; ?>">
                                        Nota de resolución (opcional)
                                    </label>
                                    <textarea
                                        id="resolucion-<?php echo $idReporteVista; ?>"
                                        name="resolucion"
                                        rows="2"
                                        maxlength="2000"
                                    ></textarea>

                                    <p>
                                        <button
                                            class="boton"
                                            type="submit"
                                            name="accion"
                                            value="resolver"
                                        >
                                            Marcar resuelto
                                        </button>

                                    </p>
                                </form>

                                <form method="POST">
                                    <input
                                        type="hidden"
                                        name="csrf_token"
                                        value="<?php echo escaparGestionReportes($csrf); ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="id_reporte"
                                        value="<?php echo $idReporteVista; ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="accion"
                                        value="descartar"
                                    >
                                    <p>
                                        <button
                                            class="boton boton-secundario"
                                            type="submit"
                                        >
                                            Descartar reporte
                                        </button>
                                    </p>
                                </form>
                            </div>
                        </article>
                    <?php endforeach; ?>
                </div>
            <?php endif; ?>
        </section>
    </main>

    <footer class="pie-admin">
        <p>Vita Sacra · Moderación responsable de la comunidad.</p>
    </footer>
    <script
        src="<?php echo escaparGestionReportes(RUTA_WEB); ?>/Recursos/Scripts/tema.js"
        defer
    ></script>
</body>
</html>