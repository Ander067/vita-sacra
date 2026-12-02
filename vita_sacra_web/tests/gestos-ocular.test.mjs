import test from 'node:test';
import assert from 'node:assert/strict';
import {
    crearDetectorGestos,
    crearDetectorConFallback,
    detectarCierreOcular,
    mapearMirada,
    miradaEstable,
    medianaMirada,
    orientarMirada,
    suavizarMirada
} from '../Recursos/Scripts/gestos-ocular.mjs';

test('falls back to CPU when the GPU delegate is unavailable', async function () {
    var delegates = [];
    var detector = { close: function () {} };
    var vision = {
        FaceLandmarker: {
            createFromOptions: async function (files, options) {
                delegates.push(options.baseOptions.delegate);
                if (options.baseOptions.delegate === 'GPU') {
                    throw new Error('GPU unavailable');
                }
                return detector;
            }
        }
    };
    var opciones = { baseOptions: { modelAssetPath: 'face.task' }, runningMode: 'VIDEO' };

    assert.equal(await crearDetectorConFallback(vision, {}, opciones), detector);
    assert.deepEqual(delegates, ['GPU', 'CPU']);
    assert.deepEqual(opciones.baseOptions, { modelAssetPath: 'face.task' });
});

function frames(detector, pose, inicio, cantidad, paso) {
    var gesto = null;
    for (var indice = 0; indice < cantidad; indice++) {
        gesto = detector.observar(pose, inicio + indice * paso) || gesto;
    }
    return gesto;
}

test('requires a neutral baseline and a deliberate nod before confirming', function () {
    var detector = crearDetectorGestos();
    frames(detector, { yaw: 0, pitch: 0.5 }, 0, 20, 50);
    assert.equal(detector.observar({ yaw: 0, pitch: 0.57 }, 1100), null);
    assert.equal(detector.observar({ yaw: 0, pitch: 0.5 }, 1400), 'si');
});

test('recognizes a deliberate left-right head shake only after returning to neutral', function () {
    var detector = crearDetectorGestos();
    frames(detector, { yaw: 0, pitch: 0.5 }, 0, 22, 50);
    assert.equal(detector.observar({ yaw: 0.16, pitch: 0.5 }, 1200), null);
    assert.equal(detector.observar({ yaw: -0.16, pitch: 0.5 }, 1450), null);
    assert.equal(detector.observar({ yaw: 0, pitch: 0.5 }, 1700), 'no');
});

test('requires neutral re-arming and ignores invalid face samples', function () {
    var detector = crearDetectorGestos();
    frames(detector, { yaw: 0, pitch: 0.5 }, 0, 20, 50);
    detector.observar({ yaw: 0, pitch: 0.57 }, 1100);
    assert.equal(detector.observar({ yaw: 0, pitch: 0.5 }, 1400), 'si');
    assert.equal(detector.observar({ yaw: 0, pitch: 0.57 }, 1500), null);
    assert.equal(detector.observar(null, 1550), null);
    frames(detector, { yaw: 0, pitch: 0.5 }, 1600, 20, 50);
    assert.equal(detector.observar({ yaw: 0, pitch: 0.57 }, 2700), null);
});

test('accepts stable calibration samples and uses their median', function () {
    var muestras = Array.from({ length: 12 }, function (_, indice) {
        return { x: 0.4 + (indice % 2) * 0.004, y: 0.6 - (indice % 2) * 0.004 };
    });
    assert.equal(miradaEstable(muestras, 0.03), true);
    muestras[11].x = 0.8;
    assert.equal(miradaEstable(muestras, 0.03), false);
    assert.deepEqual(medianaMirada([
        { x: 0.2, y: 0.4 }, { x: 0.3, y: 0.5 }, { x: 0.9, y: 0.9 }
    ]), { x: 0.3, y: 0.5 });
});

test('maps gaze coordinates through calibration and clamps them to the screen margins', function () {
    assert.deepEqual(mapearMirada(
        { x: 0.2, y: 0.4 },
        { x: [2, 0.5, -0.1], y: [-1, 0.5, 0.4] }
    ), { x: 0.5, y: 0.4 });

    assert.deepEqual(mapearMirada(
        { x: 1, y: 1 },
        { x: [1, 0, 0.2], y: [0, 1, -1.2] }
    ), { x: 0.97, y: 0.03 });
});

test('keeps gaze axes aligned with a mirrored camera preview', function () {
    var calibracion = { x: [1, 0, 0], y: [0, 1, 0] };
    var miradaIzquierda = orientarMirada({ x: 0.8, y: 0.5 }, true);
    var miradaDerecha = orientarMirada({ x: 0.2, y: 0.5 }, true);
    var miradaArriba = orientarMirada({ x: 0.5, y: 0.2 }, true);
    var miradaAbajo = orientarMirada({ x: 0.5, y: 0.8 }, true);

    assert.ok(mapearMirada(miradaIzquierda, calibracion).x <
        mapearMirada(miradaDerecha, calibracion).x);
    assert.ok(mapearMirada(miradaArriba, calibracion).y <
        mapearMirada(miradaAbajo, calibracion).y);
    assert.deepEqual(orientarMirada({ x: 0.2, y: 0.3 }, false), { x: 0.2, y: 0.3 });
    assert.equal(orientarMirada({ x: NaN, y: 0.3 }, true), null);
});

test('smooths small gaze jitter but responds faster to deliberate large movements', function () {
    var actual = { x: 0.5, y: 0.5 };
    var jitter = suavizarMirada(actual, { x: 0.51, y: 0.49 }, 60);
    var smallMovement = suavizarMirada(actual, { x: 0.52, y: 0.5 }, 60);
    var intentional = suavizarMirada(actual, { x: 0.8, y: 0.8 }, 60);

    assert.ok(jitter.x > actual.x && jitter.x < 0.51);
    assert.ok(jitter.y < actual.y && jitter.y > 0.49);
    assert.ok(smallMovement.x > 0.507);
    assert.ok(intentional.x > 0.76);
    assert.ok(intentional.y > 0.76);
});

test('detects moderate bilateral blinks with hysteresis and ignores one-eye noise', function () {
    assert.equal(detectarCierreOcular(0.57, 0.58, false), true);
    assert.equal(detectarCierreOcular(0.4, 0.34, true), true);
    assert.equal(detectarCierreOcular(0.57, 0.4, false), false);
    assert.equal(detectarCierreOcular(0.31, 0.31, true), false);
    assert.equal(detectarCierreOcular(NaN, 0.8, false), false);
});

test('does not smooth across a long tracking pause or accept invalid gaze points', function () {
    assert.deepEqual(
        suavizarMirada({ x: 0.5, y: 0.5 }, { x: 0.8, y: 0.7 }, 1000),
        { x: 0.8, y: 0.7 }
    );
    assert.equal(suavizarMirada({ x: 0.5, y: 0.5 }, { x: NaN, y: 0.7 }, 60), null);
});
