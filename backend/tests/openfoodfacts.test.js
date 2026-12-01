'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { consultar, validarCodigo, normalizar, limpiarCache } = require('../services/openFoodFacts');

// Respuesta falsa de fetch para no depender de internet en las pruebas.
const resp = (status, cuerpo) => ({ status, ok: status >= 200 && status < 300, json: async () => cuerpo });
const NUTELLA = { code: '3017624010701', status: 1, product: {
  product_name: 'Nutella', brands: 'Ferrero, Otra', quantity: '400 g', categories: 'Spreads',
  image_front_url: 'https://images.openfoodfacts.org/images/products/301/762/401/0701/front_en.100.400.jpg' } };

test.beforeEach(() => limpiarCache());

test('rechaza códigos inválidos', () => {
  for (const malo of ['', 'abc', '1234567', '123456789012345', '3017 6240', "1;DROP TABLE"]) {
    assert.throws(() => validarCodigo(malo), /8 y 14/);
  }
  assert.equal(validarCodigo(' 3017624010701 '), '3017624010701');
});

test('producto encontrado se normaliza (primera marca, imagen de OFF)', async () => {
  const r = await consultar('3017624010701', { fetchImpl: async () => resp(200, NUTELLA) });
  assert.equal(r.encontrado, true);
  assert.equal(r.nombre, 'Nutella');
  assert.equal(r.marca, 'Ferrero');
  assert.equal(r.cantidad, '400 g');
  assert.match(r.imagen_url, /^https:\/\/images\.openfoodfacts\.org\//);
});

test('código inexistente (404) devuelve encontrado=false', async () => {
  const r = await consultar('00000000', { fetchImpl: async () => resp(404, { status: 0 }) });
  assert.deepEqual(r, { encontrado: false, codigo: '00000000' });
});

test('producto sin nombre se trata como no encontrado', () => {
  assert.equal(normalizar({ status: 1, product: { brands: 'X' } }, '12345678').encontrado, false);
});

test('descarta imágenes que no son de Open Food Facts', () => {
  const r = normalizar({ status: 1, product: { product_name: 'A', image_front_url: 'https://malo.example.com/x.jpg' } }, '12345678');
  assert.equal(r.imagen_url, '');
});

test('usa la caché: la segunda consulta no llama a OFF', async () => {
  let llamadas = 0;
  const fetchImpl = async () => { llamadas++; return resp(200, NUTELLA); };
  await consultar('3017624010701', { fetchImpl });
  const segunda = await consultar('3017624010701', { fetchImpl });
  assert.equal(llamadas, 1);
  assert.equal(segunda.cache, true);
});

test('la caché vence', async () => {
  let llamadas = 0; let reloj = 0;
  const fetchImpl = async () => { llamadas++; return resp(200, NUTELLA); };
  await consultar('3017624010701', { fetchImpl, ahora: () => reloj });
  reloj = 25 * 60 * 60 * 1000;
  await consultar('3017624010701', { fetchImpl, ahora: () => reloj });
  assert.equal(llamadas, 2);
});

test('errores de OFF y de red se convierten en 503/504/502', async () => {
  await assert.rejects(consultar('3017624010701', { fetchImpl: async () => resp(503, {}) }), { status: 503 });
  await assert.rejects(consultar('3017624010701', { fetchImpl: async () => { throw new Error('red'); } }), { status: 504 });
  await assert.rejects(consultar('3017624010701', { fetchImpl: async () => ({ status: 200, ok: true, json: async () => { throw new Error('x'); } }) }), { status: 502 });
});

test('envía User-Agent y pide solo los campos necesarios', async () => {
  let url, opciones;
  await consultar('3017624010701', { fetchImpl: async (u, o) => { url = u; opciones = o; return resp(200, NUTELLA); } });
  assert.match(url, /^https:\/\/world\.openfoodfacts\.org\/api\/v2\/product\/3017624010701\?fields=/);
  assert.match(opciones.headers['User-Agent'], /\(.+\)/);
});