const valoresPermitidos = {
    'vita-sacra-tema': ['claro', 'oscuro'],
    'vita-sacra-daltonico': ['0', '1'],
    'vita-sacra-alto-contraste': ['0', '1'],
    'vita-sacra-texto': ['normal', 'grande', 'muy-grande'],
    'vita-sacra-lectura': ['0', '1'],
    'vita-sacra-dictado': ['0', '1'],
    'vita-sacra-ocular': ['0', '1'],
    'vita-sacra-ocular-consentimiento': ['0', '1']
};
var claveCalibracionOcular = 'vita-sacra-calibracion-ocular';

export const clavesPreferencias = Object.keys(valoresPermitidos).concat(claveCalibracionOcular);

function calibracionOcularValida(valor) {
    if (typeof valor !== 'string') return false;
    try {
        var calibracion = JSON.parse(valor);
        return ['x', 'y'].every(function (coordenada) {
            return Array.isArray(calibracion[coordenada]) &&
                calibracion[coordenada].length === 3 &&
                calibracion[coordenada].every(function (coeficiente) {
                    return Number.isFinite(coeficiente) && Math.abs(coeficiente) < 100;
                });
        });
    } catch (error) {
        return false;
    }
}

export function clavePreferencias(alcance, clave) {
    return 'vita-sacra-preferencias-v2:' + alcance + ':' + clave;
}

export function filtrarPreferencias(preferencias) {
    var resultado = {};
    clavesPreferencias.forEach(function (clave) {
        var valor = preferencias && preferencias[clave];
        if (clave === claveCalibracionOcular) {
            if (calibracionOcularValida(valor)) resultado[clave] = valor;
        } else if (valoresPermitidos[clave].indexOf(valor) >= 0) {
            resultado[clave] = valor;
        }
    });
    return resultado;
}

export function guardarPreferenciasPendientes(almacenamiento, hashCorreo, preferencias) {
    if (!hashCorreo) return false;
    try {
        almacenamiento.setItem(
            'vita-sacra-preferencias-pendientes:' + hashCorreo,
            JSON.stringify(filtrarPreferencias(preferencias))
        );
        return true;
    } catch (error) {
        return false;
    }
}

export function migrarPreferenciasPendientes(almacenamiento, idUsuario, hashCorreo) {
    if (!idUsuario || !hashCorreo) return { migradas: false, preferencias: {} };
    var alcance = 'usuario-' + idUsuario;
    var clavePendiente = 'vita-sacra-preferencias-pendientes:' + hashCorreo;
    try {
        var serializado = almacenamiento.getItem(clavePendiente);
        if (!serializado) return { migradas: false, preferencias: {} };

        var preferencias = filtrarPreferencias(JSON.parse(serializado));
        var migradas = {};
        Object.keys(preferencias).forEach(function (clave) {
            if (almacenamiento.getItem(clavePreferencias(alcance, clave)) === null) {
                almacenamiento.setItem(clavePreferencias(alcance, clave), preferencias[clave]);
                migradas[clave] = preferencias[clave];
            }
        });
        almacenamiento.removeItem(clavePendiente);
        return {
            migradas: Object.keys(migradas).length > 0,
            preferencias: migradas
        };
    } catch (error) {
        return { migradas: false, preferencias: {} };
    }
}
