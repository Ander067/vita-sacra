export function normalizarComando(texto) {
    return String(texto || '')
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .toLowerCase()
        .replace(/[¿?¡!,.;:]/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
}

export function prepararModosVoz(modos, inicioManual) {
    if (inicioManual) {
        return { modoDictado: false, modoComandos: false };
    }
    return {
        modoDictado: !!(modos && modos.modoDictado),
        modoComandos: !!(modos && modos.modoComandos)
    };
}

export function analizarComandoVoz(texto) {
    var comando = normalizarComando(texto);
    if (!comando) return { tipo: 'vacio' };

    if (comando === 'seleccionar') return { tipo: 'activar_comandos' };
    if (comando === 'salir' || comando === 'no') return { tipo: 'salir_campo' };
    if (comando === 'borrar todo') return { tipo: 'borrar_todo' };
    if (comando === 'borrar') return { tipo: 'borrar_uno' };
    if (comando === 'desplazar hacia arriba') return { tipo: 'desplazar', direccion: 'arriba' };
    if (comando === 'desplazar hacia abajo') return { tipo: 'desplazar', direccion: 'abajo' };

    if (/^(detener dictado|parar dictado|terminar dictado|detener|parar)$/.test(comando)) {
        return { tipo: 'detener' };
    }
    if (/^(cancelar|cancela|cancelar dictado)$/.test(comando)) {
        return { tipo: 'cancelar' };
    }
    if (/^(redactar|dictar|iniciar dictado|comenzar dictado|empezar a dictar)$/.test(comando)) {
        return { tipo: 'dictar' };
    }

    var campo = comando.match(/^(?:seleccionar|elegir|enfocar)\s+(.+)$/);
    if (campo) return { tipo: 'campo', nombre: campo[1] };

    var seccion = comando.match(/^(?:(?:ir|navegar)\s+a|abrir|entrar\s+a)\s+(.+)$/);
    if (seccion) return { tipo: 'seccion', nombre: seccion[1] };

    if (/\b(elimina|eliminar|borra|borrar|envia|enviar|publica|publicar|guarda|guardar|acepta|aceptar|confirma|confirmar|paga|pagar|comprar)\b/.test(comando)) {
        return { tipo: 'desconocido' };
    }

    return { tipo: 'seccion', nombre: comando };
}

export function resolverSeccionVoz(nombre, opciones) {
    var solicitada = normalizarComando(nombre);
    if (!solicitada) return null;
    var coincidencias = (opciones || []).filter(function (opcion) {
        return normalizarComando(opcion.nombre) === solicitada;
    });
    return coincidencias.length === 1 ? coincidencias[0] : null;
}

export function resolverCampoVoz(nombre, campos) {
    var solicitado = normalizarComando(nombre);
    if (!solicitado) return null;
    var coincidencias = (campos || []).filter(function (campo) {
        return (campo.nombres || []).some(function (etiqueta) {
            return normalizarComando(etiqueta) === solicitado;
        });
    });
    return coincidencias.length === 1 ? coincidencias[0] : null;
}

export function autorizarNavegacionConCambios(tieneCambios, confirmar) {
    if (!tieneCambios) return true;
    return typeof confirmar === 'function' && confirmar() === true;
}
