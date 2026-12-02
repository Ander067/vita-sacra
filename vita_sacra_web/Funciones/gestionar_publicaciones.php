<?php

require_once __DIR__ . '/../Conexiones/auth.php';
require_once __DIR__ . '/../Conexiones/conexion.php';
require_once __DIR__ . '/componentes/cabecera.php';

requiereRol($mysqli, 'autor', 'administrador');

$rolesActuales = obtenerRolesActuales($mysqli);
$esAdministrador = in_array('administrador', $rolesActuales, true);
$tieneRolAutor = in_array('autor', $rolesActuales, true);
$idUsuario = (int)$_SESSION['id_usr'];
$csrf = generarCSRF();

function escaparGestionPublicaciones($valor): string
{
    return htmlspecialchars(
        (string)$valor,
        ENT_QUOTES | ENT_SUBSTITUTE,
        'UTF-8'
    );
}

function postGestionPublicaciones(string $nombre): string
{
    $valor = $_POST[$nombre] ?? '';

    return is_string($valor) ? $valor : '';
}

function etiquetaEstadoPublicacion(string $estado): string
{
    $etiquetas = [
        'borrador' => 'Borrador',
        'revision' => 'En revisión',
        'correccion' => 'Requiere correcciones',
        'rechazado' => 'Rechazada',
        'publicado' => 'Publicada',
        'oculto' => 'Oculta'
    ];

    return $etiquetas[$estado] ?? 'Estado no reconocido';
}

$mensaje = '';
$tipoMensaje = '';

$mensajeRecibido = $_GET['mensaje'] ?? '';
$mensajeRecibido = is_string($mensajeRecibido)
    ? $mensajeRecibido
    : '';

if ($mensajeRecibido === 'ocultado') {
    $mensaje = 'La publicación se ocultó y la decisión quedó registrada.';
    $tipoMensaje = 'mensaje';
} elseif ($mensajeRecibido === 'restaurado') {
    $mensaje = 'La publicación volvió a estar disponible públicamente.';
    $tipoMensaje = 'mensaje';
} elseif ($mensajeRecibido === 'revision_enviada') {
    $mensaje = 'La publicación se envió a revisión.';
    $tipoMensaje = 'mensaje';
} elseif ($mensajeRecibido === 'error') {
    $mensaje = 'No se pudo completar la acción solicitada.';
    $tipoMensaje = 'mensaje-error';
}

if (
    $_SERVER['REQUEST_METHOD'] === 'POST'
    && (isset($_POST['eliminar']) || isset($_POST['restaurar']))
) {
    $accionModeracion = isset($_POST['restaurar'])
        ? 'restaurar'
        : 'ocultar';

    if (!$esAdministrador) {
        http_response_code(403);
        exit('No tienes permisos para moderar publicaciones.');
    }

    if (!verificarCSRF(postGestionPublicaciones('csrf_token'))) {
        http_response_code(403);
        exit('La solicitud no es válida. Actualiza la página e intenta nuevamente.');
    }

    $idRecibido = filter_var(
        postGestionPublicaciones('id_blog'),
        FILTER_VALIDATE_INT,
        ['options' => ['min_range' => 1]]
    );

    $observacion = trim(postGestionPublicaciones('observacion'));

    if ($idRecibido === false) {
        $mensaje = 'La publicación seleccionada no es válida.';
        $tipoMensaje = 'mensaje-error';
    } elseif ($accionModeracion === 'ocultar' && $observacion === '') {
        $mensaje = 'Escribe el motivo para ocultar la publicación.';
        $tipoMensaje = 'mensaje-error';
    } elseif (mb_strlen($observacion, 'UTF-8') > 5000) {
        $mensaje = 'El motivo no puede superar los 5,000 caracteres.';
        $tipoMensaje = 'mensaje-error';
    } else {
        $idPublicacionOcultar = (int)$idRecibido;
        $mysqli->begin_transaction();

        try {
            $bloqueo = $mysqli->prepare(
                "SELECT estatus, version_publica
                 FROM blog
                 WHERE id_blog = ?
                 FOR UPDATE"
            );

            $bloqueo->bind_param('i', $idPublicacionOcultar);
            $bloqueo->execute();
            $publicacionBloqueada = $bloqueo
                ->get_result()
                ->fetch_assoc();
            $bloqueo->close();

            $estatusRequerido = $accionModeracion === 'ocultar'
                ? 'publicado'
                : 'oculto';
            if (
                !$publicacionBloqueada
                || $publicacionBloqueada['estatus'] !== $estatusRequerido
                || $publicacionBloqueada['version_publica'] === null
            ) {
                throw new DomainException(
                    $accionModeracion === 'ocultar'
                        ? 'Solo se pueden ocultar publicaciones que estén publicadas.'
                        : 'Solo se pueden restaurar publicaciones ocultas con una versión pública.'
                );
            }

            $numeroVersionPublica =
                (int)$publicacionBloqueada['version_publica'];

            $consultaVersion = $mysqli->prepare(
                "SELECT id_version
                 FROM versiones_blog
                 WHERE blog_id = ?
                   AND numero = ?
                 LIMIT 1
                 FOR UPDATE"
            );

            $consultaVersion->bind_param(
                'ii',
                $idPublicacionOcultar,
                $numeroVersionPublica
            );

            $consultaVersion->execute();
            $versionPublica = $consultaVersion
                ->get_result()
                ->fetch_assoc();
            $consultaVersion->close();

            if (!$versionPublica) {
                throw new DomainException(
                    'No se encontró la versión pública que debe quedar registrada.'
                );
            }

            $idVersionPublica = (int)$versionPublica['id_version'];
            $decision = $accionModeracion === 'ocultar'
                ? 'oculta'
                : 'aprobada';
            $observacionDecision = $observacion !== ''
                ? $observacion
                : 'Restaurada tras revisión administrativa.';

            $registrarDecision = $mysqli->prepare(
                "INSERT INTO revisiones_blog
                    (version_id, administrador_id, decision, observacion)
                 VALUES (?, ?, ?, ?)"
            );

            $registrarDecision->bind_param(
                'iiss',
                $idVersionPublica,
                $idUsuario,
                $decision,
                $observacionDecision
            );

            $registrarDecision->execute();
            $registrarDecision->close();

            $estatusNuevo = $accionModeracion === 'ocultar'
                ? 'oculto'
                : 'publicado';
            $actualizarEstado = $mysqli->prepare(
                "UPDATE blog
                 SET estatus = ?
                 WHERE id_blog = ?
                   AND estatus = ?
                   AND version_publica = ?"
            );

            $actualizarEstado->bind_param(
                'sisi',
                $estatusNuevo,
                $idPublicacionOcultar,
                $estatusRequerido,
                $numeroVersionPublica
            );

            $actualizarEstado->execute();
            $actualizado = $actualizarEstado->affected_rows === 1;
            $actualizarEstado->close();

            if (!$actualizado) {
                throw new DomainException(
                    'No se pudo cambiar el estado de la publicación.'
                );
            }

            $mysqli->commit();

            header(
                'Location: '
                . RUTA_WEB
                . '/Funciones/gestionar_publicaciones.php?mensaje='
                . ($accionModeracion === 'ocultar' ? 'ocultado' : 'restaurado'),
                true,
                303
            );
            exit;
        } catch (DomainException $error) {
            $mysqli->rollback();
            $mensaje = $error->getMessage();
            $tipoMensaje = 'mensaje-error';
        } catch (Throwable $error) {
            $mysqli->rollback();

            error_log(
                'Vita Sacra: error al ocultar publicación, código '
                . $error->getCode()
            );

            $mensaje = 'No fue posible ocultar la publicación. Intenta nuevamente.';
            $tipoMensaje = 'mensaje-error';
        }
    }
}

$buscarRecibido = $_GET['buscar'] ?? '';
$buscar = is_string($buscarRecibido)
    ? trim(mb_substr($buscarRecibido, 0, 100, 'UTF-8'))
    : '';

$estadoFiltroRecibido = $_GET['estado'] ?? 'todas';
$estadoFiltro = is_string($estadoFiltroRecibido)
    ? $estadoFiltroRecibido
    : 'todas';
$condicionesFiltro = [
    'todas' => '1 = 1',
    'activas' => "b.estatus = 'publicado'",
    'ocultas' => "b.estatus = 'oculto'",
    'revision' => "b.estatus IN ('revision', 'correccion')",
    'reportadas' => "EXISTS (
        SELECT 1
        FROM reportes r_filtro
        WHERE r_filtro.blog_id = b.id_blog
          AND r_filtro.estatus = 'pendiente'
    )"
];
if (!isset($condicionesFiltro[$estadoFiltro])) {
    $estadoFiltro = 'todas';
}

$verTodas = $esAdministrador ? 1 : 0;
$termino = $buscar;

$consulta = $mysqli->prepare(
    "SELECT
        b.id_blog,
        b.usr_id,
        b.titulo,
        b.`desc`,
        b.img,
        b.estatus,
        b.version_publica,
        b.fecha_publicacion,
        b.fecha_creacion,
        c.nombre AS categoria,
        u.nom_usr AS autor,
        (
            SELECT v2.estatus
            FROM versiones_blog v2
            WHERE v2.blog_id = b.id_blog
            ORDER BY v2.numero DESC
            LIMIT 1
        ) AS estado_version,
        (
            SELECT r_revision.observacion
            FROM revisiones_blog r_revision
            INNER JOIN versiones_blog v_revision
                ON v_revision.id_version = r_revision.version_id
            WHERE v_revision.blog_id = b.id_blog
              AND r_revision.decision = 'oculta'
            ORDER BY r_revision.fecha DESC, r_revision.id_revision DESC
            LIMIT 1
        ) AS motivo_ocultamiento,
        (
            SELECT COUNT(*)
            FROM reportes r_pendiente
            WHERE r_pendiente.blog_id = b.id_blog
              AND r_pendiente.estatus = 'pendiente'
        ) AS reportes_pendientes
     FROM blog b
     INNER JOIN usuario u
        ON u.id_usr = b.usr_id
     LEFT JOIN categorias c
        ON c.id_categoria = b.categoria_id
     WHERE (? = 1 OR b.usr_id = ?)
       AND (? = '' OR b.titulo LIKE CONCAT('%', ?, '%'))
       AND {$condicionesFiltro[$estadoFiltro]}
     ORDER BY b.fecha_creacion DESC"
);

$consulta->bind_param(
    'iiss',
    $verTodas,
    $idUsuario,
    $buscar,
    $termino
);

$consulta->execute();
$publicaciones = $consulta
    ->get_result()
    ->fetch_all(MYSQLI_ASSOC);
$consulta->close();

$nombreUsuario = escaparGestionPublicaciones(
    $_SESSION['nom_usr'] ?? 'Usuario'
);

$enlacePanel = $esAdministrador
    ? RUTA_WEB . '/Dashboards/dashboard_admin.php'
    : RUTA_WEB . '/Dashboards/dashboard_autor.php';

$nombreNavGlobal = $_SESSION['nom_usr'] ?? 'Mi cuenta';
if (!is_string($nombreNavGlobal)) {
    $nombreNavGlobal = 'Mi cuenta';
}
$rolNavGlobal = (in_array('administrador', $rolesActuales, true) ? 'administrador' : 'autor');
?>

<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Mis publicaciones | Vita Sacra</title>
    <link
        rel="stylesheet"
        href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Recursos/Estilos/styles.css"
    >
</head>
<body>
    <?php
    vitaSacraRenderCabecera(
        $nombreNavGlobal,
        $rolNavGlobal,
        'gestionar',
        $csrf
    );
    ?>
    <main class="contenedor contenedor-inicio">
        <header>
            <h1>
                <?php
                echo $esAdministrador
                    ? 'Gestionar publicaciones'
                    : 'Mis publicaciones';
                ?>
            </h1>
            <p class="subtitulo">
                Sesión de <?php echo $nombreUsuario; ?>
            </p>
        </header>

        <nav class="enlaces" aria-label="Navegación">
            <a href="<?php echo escaparGestionPublicaciones($enlacePanel); ?>">
                Volver a mi panel
            </a>

            <a href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/publicaciones.php">
                Crear borrador
            </a>

            <?php if ($esAdministrador): ?>
                <a href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/revisar_publicaciones.php">
                    Revisar publicaciones pendientes
                </a>
            <?php endif; ?>
        </nav>

        <?php if ($mensaje !== ''): ?>
            <div
                class="<?php echo escaparGestionPublicaciones($tipoMensaje); ?>"
                role="status"
                aria-live="polite"
            >
                <?php echo escaparGestionPublicaciones($mensaje); ?>
            </div>
        <?php endif; ?>

        <form
            method="GET"
            action="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/gestionar_publicaciones.php"
        >
            <label for="buscar">Buscar por título</label>
            <input
                type="search"
                id="buscar"
                name="buscar"
                maxlength="100"
                value="<?php echo escaparGestionPublicaciones($buscar); ?>"
            >
            <?php if ($esAdministrador): ?>
                <label for="estado">Filtrar publicaciones</label>
                <select id="estado" name="estado">
                    <option value="todas" <?php echo $estadoFiltro === 'todas' ? 'selected' : ''; ?>>Todas</option>
                    <option value="activas" <?php echo $estadoFiltro === 'activas' ? 'selected' : ''; ?>>Activas</option>
                    <option value="ocultas" <?php echo $estadoFiltro === 'ocultas' ? 'selected' : ''; ?>>Ocultas</option>
                    <option value="revision" <?php echo $estadoFiltro === 'revision' ? 'selected' : ''; ?>>En revisión o corrección</option>
                    <option value="reportadas" <?php echo $estadoFiltro === 'reportadas' ? 'selected' : ''; ?>>Con reportes pendientes</option>
                </select>
            <?php endif; ?>
            <button type="submit">Buscar</button>
        </form>

        <section aria-labelledby="listado-titulo">
            <h2 id="listado-titulo">
                <?php
                echo $esAdministrador
                    ? 'Publicaciones registradas'
                    : 'Tus publicaciones';
                ?>
                (<?php echo count($publicaciones); ?>)
            </h2>

            <?php if ($publicaciones === []): ?>
                <article class="tarjeta">
                    <p>
                        <?php
                        echo $buscar !== ''
                            ? 'No se encontraron publicaciones con ese título.'
                            : 'No hay publicaciones para mostrar.';
                        ?>
                    </p>
                </article>
            <?php else: ?>
                <?php foreach ($publicaciones as $publicacion): ?>
                    <?php
                    $estado = is_string($publicacion['estatus'] ?? null)
                        ? $publicacion['estatus']
                        : '';

                    $idPublicacion = (int)$publicacion['id_blog'];
                    $esPropietario =
                        (int)$publicacion['usr_id'] === $idUsuario;
                    $sinVersionPublica =
                        $publicacion['version_publica'] === null;

                    $estadoEditable = in_array(
                        $estado,
                        ['borrador', 'correccion', 'publicado', 'oculto', 'rechazado'],
                        true
                    );
                    $versionEditable = in_array(
                        $publicacion['estado_version'],
                        ['borrador', 'correccion', 'rechazado', 'publicado'],
                        true
                    );

                    $puedeEditar = !$esAdministrador
                        && $esPropietario
                        && $estadoEditable
                        && $versionEditable;

                    $puedeEnviarRevision = !$esAdministrador
                        && $tieneRolAutor
                        && $esPropietario
                        && in_array($estado, ['borrador', 'correccion', 'oculto'], true)
                        && in_array($publicacion['estado_version'], ['borrador', 'correccion'], true);

                    $puedeOcultar = $esAdministrador
                        && $estado === 'publicado'
                        && !$sinVersionPublica;
                    $puedeRestaurar = $esAdministrador
                        && $estado === 'oculto'
                        && !$sinVersionPublica;

                    $idCampoObservacion =
                        'observacion_' . $idPublicacion;
                    ?>

                    <article class="tarjeta">
                        <h3>
                            <?php
                            echo escaparGestionPublicaciones(
                                $publicacion['titulo']
                            );
                            ?>
                        </h3>

                        <p>
                            Categoría:
                            <?php
                            echo escaparGestionPublicaciones(
                                $publicacion['categoria'] ?? 'Sin categoría'
                            );
                            ?>
                        </p>

                        <p>
                            Estado:
                            <?php
                            echo escaparGestionPublicaciones(
                                etiquetaEstadoPublicacion($estado)
                            );
                            ?>
                        </p>

                        <?php if ($esAdministrador): ?>
                            <p>
                                Autor:
                                <?php echo escaparGestionPublicaciones($publicacion['autor']); ?>
                            </p>
                            <?php if ((int)$publicacion['reportes_pendientes'] > 0): ?>
                                <p>
                                    <a href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/gestionar_reportes.php">
                                        <?php echo (int)$publicacion['reportes_pendientes']; ?> reporte(s) pendiente(s)
                                    </a>
                                </p>
                            <?php endif; ?>
                        <?php elseif ($estado === 'oculto'): ?>
                            <div class="mensaje-error" role="status">
                                <strong>Motivo de ocultamiento:</strong>
                                <?php
                                echo nl2br(
                                    escaparGestionPublicaciones(
                                        $publicacion['motivo_ocultamiento']
                                            ?? 'Consulta el historial editorial para ver la observación.'
                                    )
                                );
                                ?>
                                <p>
                                    Corrige el contenido y envíalo a revisión.
                                    La publicación seguirá oculta hasta una
                                    decisión editorial.
                                </p>
                            </div>
                        <?php endif; ?>

                        <p>
                            Creada:
                            <?php
                            echo escaparGestionPublicaciones(
                                date(
                                    'd/m/Y H:i',
                                    strtotime($publicacion['fecha_creacion'])
                                )
                            );
                            ?>
                        </p>

                        <a
                            href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/historial_publicacion.php?id=<?php echo $idPublicacion; ?>"
                        >
                            Ver historial editorial
                        </a>

                        <?php if ($puedeEditar): ?>
                            <a
                                href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/editar_publicacion.php?id=<?php echo $idPublicacion; ?>"
                            >
                                Editar
                            </a>
                        <?php endif; ?>

                        <?php if ($puedeEnviarRevision): ?>
                            <a
                                href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/enviar_revision.php?id=<?php echo $idPublicacion; ?>"
                            >
                                Enviar a revisión
                            </a>
                        <?php endif; ?>

                        <?php if ($esAdministrador && $publicacion['version_publica'] !== null): ?>
                            <a
                                href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/ver_publicacion.php?id=<?php echo $idPublicacion; ?>"
                            >
                                Ver publicación
                            </a>
                        <?php endif; ?>

                        <?php if ($esAdministrador && $estado === 'revision'): ?>
                            <a
                                href="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/revisar_publicaciones.php?id=<?php echo $idPublicacion; ?>"
                            >
                                Revisar publicación
                            </a>
                        <?php endif; ?>

                        <?php if ($puedeOcultar): ?>
                            <form
                                method="POST"
                                action="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/gestionar_publicaciones.php"
                                onsubmit="return confirm('¿Deseas ocultar esta publicación?');"
                            >
                                <input
                                    type="hidden"
                                    name="csrf_token"
                                    value="<?php echo escaparGestionPublicaciones($csrf); ?>"
                                >
                                <input
                                    type="hidden"
                                    name="id_blog"
                                    value="<?php echo $idPublicacion; ?>"
                                >

                                <label for="<?php echo escaparGestionPublicaciones($idCampoObservacion); ?>">
                                    Motivo para ocultarla
                                </label>
                                <textarea
                                    id="<?php echo escaparGestionPublicaciones($idCampoObservacion); ?>"
                                    name="observacion"
                                    maxlength="5000"
                                    rows="3"
                                    required
                                ></textarea>

                                <button
                                    type="submit"
                                    name="eliminar"
                                    class="boton-secundario"
                                >
                                    Ocultar publicación
                                </button>
                            </form>
                        <?php endif; ?>

                        <?php if ($puedeRestaurar): ?>
                            <form
                                method="POST"
                                action="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Funciones/gestionar_publicaciones.php"
                            >
                                <input
                                    type="hidden"
                                    name="csrf_token"
                                    value="<?php echo escaparGestionPublicaciones($csrf); ?>"
                                >
                                <input
                                    type="hidden"
                                    name="id_blog"
                                    value="<?php echo $idPublicacion; ?>"
                                >
                                <label for="restaurar_<?php echo $idPublicacion; ?>">
                                    Nota de restauración (opcional)
                                </label>
                                <textarea
                                    id="restaurar_<?php echo $idPublicacion; ?>"
                                    name="observacion"
                                    maxlength="5000"
                                    rows="2"
                                ></textarea>
                                <button
                                    type="submit"
                                    name="restaurar"
                                    class="boton"
                                >
                                    Restaurar publicación
                                </button>
                            </form>
                        <?php endif; ?>
                    </article>
                <?php endforeach; ?>
            <?php endif; ?>
        </section>
    </main>
    <script
        src="<?php echo escaparGestionPublicaciones(RUTA_WEB); ?>/Recursos/Scripts/tema.js"
        defer
    ></script>
</body>
</html>