import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const login = readFileSync(new URL('../Funciones/login.php', import.meta.url), 'utf8');
const styles = readFileSync(new URL('../Recursos/Estilos/styles.css', import.meta.url), 'utf8');
const tema = readFileSync(new URL('../Recursos/Scripts/tema.js', import.meta.url), 'utf8');

test('keeps login accessibility controls compact and help in a dismissible dialog', function () {
    const panel = login.match(/<details class="panel-apoyo-accesible">([\s\S]*?)<\/details>/);
    assert.ok(panel, 'login accessibility panel should remain collapsible');
    assert.match(panel[1], /data-accesibilidad="lectura"/);
    assert.match(panel[1], /data-accesibilidad="dictado"/);
    assert.match(panel[1], /data-accesibilidad="ocular"/);
    assert.match(panel[1], /class="estado-ocular" role="status"/);
    assert.match(panel[1], /data-ayuda-accesibilidad/);
    assert.doesNotMatch(panel[1], /id="ayuda-(dictado|ocular)"/);

    assert.match(login, /<dialog[\s\S]*?id="ayuda-accesibilidad-login"/);
    assert.match(login, /data-cerrar-ayuda-accesibilidad/);
    assert.match(tema, /showModal\(\)/);
    assert.match(tema, /addEventListener\('close'/);

    const responsivePanel = styles.match(/\.controles-apoyo-accesible\s*\{([^}]*)\}/);
    assert.ok(responsivePanel);
    assert.match(responsivePanel[1], /grid-template-columns:\s*(?:minmax\(0,\s*1fr\)|1fr)/);
    const switchStyles = styles.match(/\.controles-apoyo-accesible button\[role="switch"\]\s*\{([^}]*)\}/);
    assert.ok(switchStyles);
    assert.match(switchStyles[1], /word-break:\s*normal/);
    assert.doesNotMatch(switchStyles[1], /overflow-wrap:\s*anywhere/);
});
