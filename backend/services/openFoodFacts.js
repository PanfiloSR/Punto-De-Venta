'use strict';
// Servicio que consulta Open Food Facts (API v2) y normaliza la respuesta.
// No depende de Express: así se puede probar solo con `node --test`.

const BASE = 'https://world.openfoodfacts.org/api/v2/product';
// Pedimos solo los campos que usamos (respuesta más pequeña y rápida).
const CAMPOS = 'code,product_name,product_name_es,brands,quantity,categories,image_front_url';
// Open Food Facts pide un User-Agent propio con la forma "App/Version (correo)".
const USER_AGENT = process.env.OFF_USER_AGENT || 'PuntoDeVentaUPP/1.0 (cambia-este-correo@ejemplo.com)';

const TTL_ENCONTRADO_MS = 24 * 60 * 60 * 1000; // 24 h
const TTL_NO_ENCONTRADO_MS = 60 * 60 * 1000;   // 1 h
const MAX_CACHE = 500;
const cache = new Map(); // codigo -> { datos, vence }

class ErrorOFF extends Error {
  constructor(status, mensaje) { super(mensaje); this.status = status; }
}

// 1) Solo dígitos, 8 a 14 (EAN-8, UPC-A, EAN-13, GTIN-14). Evita enviar basura a un servicio externo.
function validarCodigo(codigo) {
  const c = String(codigo ?? '').trim();
  if (!/^\d{8,14}$/.test(c)) {
    throw new ErrorOFF(400, 'El código de barras debe tener entre 8 y 14 dígitos.');
  }
  return c;
}

// "Marca A, Marca B" -> "Marca A"
function primerValor(texto) {
  return String(texto ?? '').split(',')[0].trim();
}

// 2) Convierte la respuesta cruda de OFF en un objeto simple para Flutter.
function normalizar(json, codigo) {
  const p = json && json.product;
  if (!p || json.status === 0) return { encontrado: false, codigo };
  const nombre = String(p.product_name_es || p.product_name || '').trim();
  if (!nombre) return { encontrado: false, codigo }; // sin nombre no sirve para el alta
  // Solo aceptamos imágenes alojadas por Open Food Facts (por seguridad, no cualquier URL).
  const img = typeof p.image_front_url === 'string' ? p.image_front_url : '';
  const imagenValida = /^https:\/\/images\.openfoodfacts\.(org|net)\/\S+$/.test(img) && img.length <= 2048;
  return {
    encontrado: true,
    codigo,
    nombre: nombre.slice(0, 180),
    marca: primerValor(p.brands).slice(0, 120),
    cantidad: String(p.quantity ?? '').trim().slice(0, 60),
    categorias: String(p.categories ?? '').slice(0, 300),
    imagen_url: imagenValida ? img : '',
    fuente: 'Open Food Facts (ODbL)',
  };
}

function guardar(codigo, datos, ahora) {
  if (cache.size >= MAX_CACHE) cache.delete(cache.keys().next().value); // borra la más antigua
  const ttl = datos.encontrado ? TTL_ENCONTRADO_MS : TTL_NO_ENCONTRADO_MS;
  cache.set(codigo, { datos, vence: ahora + ttl });
}

// 3) Consulta con caché, tiempo límite y errores claros.
async function consultar(codigoCrudo, { fetchImpl = fetch, ahora = Date.now } = {}) {
  const codigo = validarCodigo(codigoCrudo);

  const enCache = cache.get(codigo);
  if (enCache && enCache.vence > ahora()) return { ...enCache.datos, cache: true };

  let respuesta;
  try {
    respuesta = await fetchImpl(`${BASE}/${codigo}?fields=${CAMPOS}`, {
      headers: { 'User-Agent': USER_AGENT, Accept: 'application/json' },
      signal: AbortSignal.timeout(6000),
    });
  } catch {
    throw new ErrorOFF(504, 'Open Food Facts no respondió a tiempo.');
  }

  let datos;
  if (respuesta.status === 404) {
    datos = { encontrado: false, codigo }; // v2 responde 404 cuando el código no existe
  } else if (!respuesta.ok) {
    throw new ErrorOFF(503, 'Open Food Facts no está disponible por ahora.');
  } else {
    let json;
    try { json = await respuesta.json(); }
    catch { throw new ErrorOFF(502, 'Open Food Facts devolvió una respuesta inválida.'); }
    datos = normalizar(json, codigo);
  }

  guardar(codigo, datos, ahora());
  return datos;
}

function limpiarCache() { cache.clear(); } // solo para pruebas

module.exports = { consultar, validarCodigo, normalizar, limpiarCache, ErrorOFF };