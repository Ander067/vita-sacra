<?php

require_once __DIR__ . '/../Conexiones/auth.php';
require_once __DIR__ . '/../Conexiones/conexion.php';

requiereRol($mysqli, 'administrador');

function escaparModeracionComentarios($valor): string
{
    return htmlspecialchars(
        (string)$valor,
        ENT_QUOTES | ENT_SUBSTITUTE,
        'UTF-8'
    );
}

if (!isset($_SESSION['flash_moderacion_comentarios'])) {
    $_SESSION['flash_moderacion_comentarios'] = null;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $csrf = $_POST['csrf_token'] ?? '';

    if (!verificarCSRF($csrf)) {
        $_SESSION['flash_moderacion_comentarios'] = [
            'tipo' => 'error',
            'mensaje' => 'La solicitud venció. Actualiza la página e inténtalo nuevamente.'
        ];

        header(
            'Location: ' . RUTA_WEB . '/Funciones/moderar_comentarios.php',
            true,
            303
        );
        exit;
    }

    $accion = $_POST['accion'] ?? '';
    $idRecibido = $_POST['id_com'] ?? null;
    $idComentario = is_scalar($idRecibido)
        ? filter_var(
            $idRecibido,
            FILTER_VALIDATE_INT,
            ['options' => ['min_range' => 1]]
        )
        : false;

    $accionesPermitidas = [
        'aprobar' => [
            'estado' => 1,
            'esperados' => [2, 2],
            'mensaje' => 'El comentario fue aprobado y ya puede mostrarse públicamente.',
            'resolucion' => 'Comentario aprobado tras revisión administrativa.'
        ],
        'ocultar' => [
            'estado' => 3,
            'esperados' => [1, 2],
            'mensaje' => 'El comentario fue ocultado.',
            'resolucion' => 'Comentario ocultado tras revisión administrativa.'
        ],
        'restaurar' => [
            'estado' => 1,
            'esperados' => [3, 3],
            'mensaje' => 'El comentario volvió a estar disponible públicamente.',
            'resolucion' => 'Comentario restaurado tras revisión administrativa.'
        ],
        'resolver_reporte' => [
            'mensaje' => 'El reporte del comentario fue marcado como resuelto.',
            'resolucion' => 'Reporte revisado en la bandeja de moderación.'
        ]
    ];

    if (
        !is_string($accion)
        || !isset($accionesPermitidas[$accion])
        || $idComentario === false
    ) {
        $_SESSION['flash_moderacion_comentarios'] = [
            'tipo' => 'error',
            'mensaje' => 'La acción solicitada no es válida.'
        ];

        header(
            'Location: ' . RUTA_WEB . '/Funciones/moderar_comentarios.php',
            true,
            303
        );
        exit;
    }

    $accionSeleccionada = $accionesPermitidas[$accion];
    $mysqli->begin_transaction();

    try {
        if ($accion !== 'resolver_reporte') {
            $actualizarComentario = $mysqli->prepare(
                "UPDATE comentarios
                 SET estatus = ?
                 WHERE id_com = ?
                   AND estatus IN (?, ?)"
            );
            $estadoEsperadoPrimero = $accionSeleccionada['esperados'][0];
            $estadoEsperadoSegundo = $accionSeleccionada['esperados'][1];
            $actualizarComentario->bind_param(
                'iiii',
                $accionSeleccionada['estado'],
                $idComentario,
                $estadoEsperadoPrimero,
                $estadoEsperadoSegundo
            );
            $actualizarComentario->execute();
            $actualizado = $actualizarComentario->affected_rows === 1;
            $actualizarComentario->close();

            if (!$actualizado) {
                throw new DomainException(
                    'El comentario ya no está en ese estado o no se encontró.'
                );
            }
        }

        $administradorId = (int)$_SESSION['id_usr'];
        $actualizarReportes = $mysqli->prepare(
            "UPDATE reportes
             SET estatus = 'resuelto',
                 administrador_id = ?,
                 resolucion = ?
             WHERE com_id = ?
               AND estatus = 'pendiente'"
        );
        $actualizarReportes->bind_param(
            'isi',
            $administradorId,
            $accionSeleccionada['resolucion'],
            $idComentario
        );
        $actualizarReportes->execute();
        $reportesActualizados = $actualizarReportes->affected_rows;
        $actualizarReportes->close();

        if ($accion === 'resolver_reporte' && $reportesActualizados < 1) {
            throw new DomainException(
                'El comentario ya no tiene reportes pendientes.'
            );
        }

        $mysqli->commit();
        $mensaje = $accionSeleccionada['mensaje'];
        $tipo = 'exito';
    } catch (DomainException $error) {
        $mysqli->rollback();
        $mensaje = $error->getMessage();
        $tipo = 'error';
    } catch (Throwable $error) {
        $mysqli->rollback();
        error_log(
            'Vita Sacra: error al moderar comentario, código '
            . $error->getCode()
        );
        $mensaje = 'No fue posible moderar el comentario. Intenta nuevamente.';
        $tipo = 'error';
    }

    $_SESSION['flash_moderacion_comentarios'] = [
        'tipo' => $tipo,
        'mensaje' => $mensaje
    ];

    header(
        'Location: ' . RUTA_WEB . '/Funciones/moderar_comentarios.php',
        true,
        303
    );
    exit;
}

$flash = $_SESSION['flash_moderacion_comentarios'];
unset($_SESSION['flash_moderacion_comentarios']);

$filtroRecibido = $_GET['estado'] ?? 'pendientes';
$filtro = is_string($filtroRecibido) ? $filtroRecibido : 'pendientes';
$condicionesFiltro = [
    'todos' => '1 = 1',
    'pendientes' => 'c.estatus = 2',
    'publicados' => 'c.estatus = 1',
    'ocultos' => 'c.estatus IN (0, 3)',
    'reportados' => "EXISTS (
        SELECT 1
        FROM reportes r_filtro
        WHERE r_filtro.com_id = c.id_com
          AND r_filtro.estatus = 'pendiente'
    )"
];
if (!isset($condicionesFiltro[$filtro])) {
    $filtro = 'pendientes';
}

$consultaPendientes = $mysqli->prepare(
    "SELECT
        c.id_com,
        c.comentario,
        c.fecha,
        c.estatus,
        u.nom_usr AS usuario,
        b.id_blog,
        b.titulo AS publicacion,
        em.resultado AS motivo_resultado,
        em.detalle AS motivo_detalle,
        (
            SELECT COUNT(*)
            FROM reportes r_pendientes
            WHERE r_pendientes.com_id = c.id_com
              AND r_pendientes.estatus = 'pendiente'
        ) AS reportes_pendientes,
        (
            SELECT GROUP_CONCAT(
                DISTINCT r_motivo.motivo
                ORDER BY r_motivo.fecha DESC
                SEPARATOR ' · '
            )
            FROM reportes r_motivo
            WHERE r_motivo.com_id = c.id_com
              AND r_motivo.estatus = 'pendiente'
        ) AS motivos_reportes
     FROM comentarios c
     INNER JOIN usuario u
        ON u.id_usr = c.usr_id
     INNER JOIN blog b
        ON b.id_blog = c.blog_id
     LEFT JOIN evaluaciones_moderacion em
        ON em.id_evaluacion = (
            SELECT MAX(em_reciente.id_evaluacion)
            FROM evaluaciones_moderacion em_reciente
            WHERE em_reciente.com_id = c.id_com
        )
     WHERE {$condicionesFiltro[$filtro]}
     ORDER BY c.fecha ASC, c.id_com ASC
     "
);

$consultaPendientes->execute();
$comentarios = $consultaPendientes
    ->get_result()
    ->fetch_all(MYSQLI_ASSOC);
$consultaPendientes->close();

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
        content="Revisa y modera los comentarios de Vita Sacra."
    >
    <title>Moderación de comentarios | Vita Sacra</title>
    <link
        rel="stylesheet"
        href="<?php echo escaparModeracionComentarios(RUTA_WEB); ?>/Recursos/Estilos/styles.css"
    >
</head>
<body>
    <?php
    vitaSacraRenderCabecera(
        'Administración',
        'administrador',
        'comentarios',
        $csrf
    );
    ?>

    <main class="contenedor-admin">
        <section class="presentacion-admin">
            <div>
                <h1>Moderación de comentarios</h1>
                <p>
                    Revisa las participaciones pendientes antes de hacerlas
                    visibles en las publicaciones.
                </p>
            </div>

            <span class="insignia-admin">
                <?php echo count($comentarios); ?> pendientes
            </span>
        </section>

        <?php if (is_array($flash)): ?>
            <div
                class="<?php echo $flash['tipo'] === 'exito' ? 'mensaje-exito' : 'mensaje-error'; ?>"
                role="status"
            >
                <?php echo escaparModeracionComentarios($flash['mensaje']); ?>
            </div>
        <?php endif; ?>

        <section class="seccion-admin" aria-labelledby="titulo-pendientes">
            <div class="encabezado-seccion-admin">
                <div>
                    <h2 id="titulo-pendientes">Comentarios de la comunidad</h2>
                    <p>
                        Consulta comentarios publicados, pendientes,
                        ocultos y reportados. La identidad de quien reporta
                        no se muestra en esta bandeja.
                    </p>
                </div>
            </div>

            <form method="GET" class="formulario-filtros">
                <label for="filtro-estado-comentario">Mostrar</label>
                <select id="filtro-estado-comentario" name="estado">
                    <option value="pendientes" <?php echo $filtro === 'pendientes' ? 'selected' : ''; ?>>Pendientes</option>
                    <option value="reportados" <?php echo $filtro === 'reportados' ? 'selected' : ''; ?>>Con reportes pendientes</option>
                    <option value="publicados" <?php echo $filtro === 'publicados' ? 'selected' : ''; ?>>Publicados</option>
                    <option value="ocultos" <?php echo $filtro === 'ocultos' ? 'selected' : ''; ?>>Ocultos o retirados</option>
                    <option value="todos" <?php echo $filtro === 'todos' ? 'selected' : ''; ?>>Todos</option>
                </select>
                <button class="boton" type="submit">Aplicar filtro</button>
            </form>

            <?php if ($comentarios === []): ?>
                <div class="tarjeta-actividad">
                    <h3>No hay comentarios para este filtro</h3>
                    <p>La bandeja de moderación está al día.</p>
                </div>
            <?php else: ?>
                <div class="actividad-admin">
                    <?php foreach ($comentarios as $comentario): ?>
                        <?php
                        $estadoComentario = (int)$comentario['estatus'];
                        $nombreEstado = [
                            0 => 'Retirado',
                            1 => 'Publicado',
                            2 => 'Pendiente',
                            3 => 'Oculto'
                        ][$estadoComentario] ?? 'Estado desconocido';
                        $cantidadReportes = (int)(
                            $comentario['reportes_pendientes'] ?? 0
                        );
                        ?>
                        <article class="tarjeta-actividad">
                            <p>
                                <span class="estado <?php echo $estadoComentario === 2 ? 'estado-pendiente' : ''; ?>">
                                    <?php echo escaparModeracionComentarios($nombreEstado); ?>
                                </span>
                                <?php if ($cantidadReportes > 0): ?>
                                    <span class="etiqueta">
                                        <?php echo $cantidadReportes; ?>
                                        <?php echo $cantidadReportes === 1 ? 'reporte pendiente' : 'reportes pendientes'; ?>
                                    </span>
                                <?php endif; ?>
                            </p>

                            <h3>
                                <?php
                                echo escaparModeracionComentarios(
                                    $comentario['publicacion']
                                );
                                ?>
                            </h3>

                            <p>
                                <strong>
                                    <?php
                                    echo escaparModeracionComentarios(
                                        $comentario['usuario']
                                    );
                                    ?>
                                </strong>
                                ·
                                <?php
                                $marcaTiempo = strtotime($comentario['fecha']);
                                echo $marcaTiempo === false
                                    ? 'Fecha no disponible'
                                    : escaparModeracionComentarios(
                                        date('d/m/Y H:i', $marcaTiempo)
                                    );
                                ?>
                            </p>

                            <?php
                            $resultadoMotivo = trim(
                                (string)($comentario['motivo_resultado'] ?? '')
                            );
                            $detalleMotivo = trim(
                                (string)($comentario['motivo_detalle'] ?? '')
                            );

                            $detalleTecnico = (
                                $detalleMotivo === ''
                                || stripos(
                                    $detalleMotivo,
                                    'Falla técnica'
                                ) !== false
                                || stripos(
                                    $detalleMotivo,
                                    'Error durante'
                                ) !== false
                                || stripos(
                                    $detalleMotivo,
                                    'no está configurada'
                                ) !== false
                                || stripos(
                                    $detalleMotivo,
                                    'no respondió'
                                ) !== false
                            );

                            if ($detalleTecnico):
                            ?>
                                <p>
                                    <strong>Motivo:</strong>
                                    Falla técnica o servicio no disponible;
                                    revisión conservadora pendiente.
                                </p>
                            <?php else: ?>
                                <p>
                                    <strong>Motivo:</strong>
                                    <?php
                                    echo escaparModeracionComentarios(
                                        $resultadoMotivo === 'bloqueado'
                                            ? 'Contenido con nivel alto de riesgo.'
                                            : 'Posible contenido que requiere revisión humana.'
                                    );
                                    ?>
                                </p>
                            <?php endif; ?>

                            <?php if ($cantidadReportes > 0): ?>
                                <h4>Motivo o descripción del reporte</h4>
                                <p>
                                    <?php
                                    echo nl2br(
                                        escaparModeracionComentarios(
                                            $comentario['motivos_reportes'] ?? ''
                                        )
                                    );
                                    ?>
                                </p>
                            <?php endif; ?>

                            <p>
                                <?php
                                echo nl2br(
                                    escaparModeracionComentarios(
                                        $comentario['comentario']
                                    )
                                );
                                ?>
                            </p>

                            <p>
                                <a
                                    href="<?php echo escaparModeracionComentarios(RUTA_WEB); ?>/Funciones/ver_publicacion.php?id=<?php echo (int)$comentario['id_blog']; ?>#comentarios"
                                >
                                    Ver publicación
                                </a>
                            </p>

                            <div class="enlaces">
                                <?php if ($estadoComentario === 2): ?>
                                    <form method="POST">
                                    <input
                                        type="hidden"
                                        name="csrf_token"
                                        value="<?php echo escaparModeracionComentarios($csrf); ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="id_com"
                                        value="<?php echo (int)$comentario['id_com']; ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="accion"
                                        value="aprobar"
                                    >
                                    <p>
                                        <button class="boton" type="submit">
                                            Aprobar
                                        </button>
                                    </p>
                                    </form>

                                    <form method="POST">
                                    <input
                                        type="hidden"
                                        name="csrf_token"
                                        value="<?php echo escaparModeracionComentarios($csrf); ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="id_com"
                                        value="<?php echo (int)$comentario['id_com']; ?>"
                                    >
                                    <input
                                        type="hidden"
                                        name="accion"
                                        value="ocultar"
                                    >
                                    <p>
                                        <button
                                            class="boton boton-secundario"
                                            type="submit"
                                        >
                                            Ocultar
                                        </button>
                                    </p>
                                    </form>
                                <?php elseif ($estadoComentario === 1): ?>
                                    <form method="POST">
                                        <input
                                            type="hidden"
                                            name="csrf_token"
                                            value="<?php echo escaparModeracionComentarios($csrf); ?>"
                                        >
                                        <input
                                            type="hidden"
                                            name="id_com"
                                            value="<?php echo (int)$comentario['id_com']; ?>"
                                        >
                                        <input
                                            type="hidden"
                                            name="accion"
                                            value="ocultar"
                                        >
                                        <p>
                                            <button
                                                class="boton boton-secundario"
                                                type="submit"
                                            >
                                                Ocultar comentario
                                            </button>
                                        </p>
                                    </form>
                                <?php elseif ($estadoComentario === 3): ?>
                                    <form method="POST">
                                        <input
                                            type="hidden"
                                            name="csrf_token"
                                            value="<?php echo escaparModeracionComentarios($csrf); ?>"
                                        >
                                        <input
                                            type="hidden"
                                            name="id_com"
                                            value="<?php echo (int)$comentario['id_com']; ?>"
                                        >
                                        <input
                                            type="hidden"
                                            name="accion"
                                            value="restaurar"
                                        >
                                        <p>
                                            <button class="boton" type="submit">
                                                Restaurar comentario
                                            </button>
                                        </p>
                                    </form>
                                <?php endif; ?>
                                <?php if ($cantidadReportes > 0): ?>
                                    <form method="POST">
                                        <input
                                            type="hidden"
                                            name="csrf_token"
                                            value="<?php echo escaparModeracionComentarios($csrf); ?>"
                                        >
                                        <input
                                            type="hidden"
                                            name="id_com"
                                            value="<?php echo (int)$comentario['id_com']; ?>"
                                        >
                                        <input
                                            type="hidden"
                                            name="accion"
                                            value="resolver_reporte"
                                        >
                                        <p>
                                            <button
                                                class="boton boton-secundario"
                                                type="submit"
                                            >
                                                Marcar reportes como resueltos
                                            </button>
                                        </p>
                                    </form>
                                <?php endif; ?>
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
        src="<?php echo htmlspecialchars(RUTA_WEB, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8'); ?>/Recursos/Scripts/tema.js"
        defer
    ></script>
</body>
</html>