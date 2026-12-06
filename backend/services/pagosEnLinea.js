'use strict';
// Consultas de SOLO LECTURA sobre pagos en línea. No depende de la librería de Stripe,
// y si algo falla devuelve "sin pagos" para no romper nunca el listado de solicitudes.

async function reservasPagadas(pool, ids) {
  const lista = [...new Set((ids || []).map(Number).filter(Number.isSafeInteger))];
  if (!lista.length) return new Set();
  try {
    const t = await pool.query("SELECT to_regclass('public.pagos_stripe') AS t");
    if (!t.rows[0].t) return new Set();
    const r = await pool.query(
      "SELECT request_id FROM pagos_stripe WHERE estado='pagado' AND request_id = ANY($1::text[])",
      [lista.map((i) => `RESERVA:${i}`)]);
    return new Set(r.rows.map((x) => Number(String(x.request_id).slice(8)))); // 'RESERVA:' = 8 caracteres
  } catch (e) {
    console.error('[pagos en línea]', e.message);
    return new Set();
  }
}

module.exports = { reservasPagadas };
