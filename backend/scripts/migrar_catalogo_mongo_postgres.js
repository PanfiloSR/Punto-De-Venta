// Preparacion de migracion: importa productos de Mongo a PostgreSQL sin cambiar ventas.
// Por defecto SOLO SIMULA. Para importar: node scripts/migrar_catalogo_mongo_postgres.js --apply
// No sincroniza existencias tras la importacion. Mantener ventas en Mongo hasta el corte transaccional.
require('dotenv').config();
// DNS alternativo para Atlas en equipos donde el SRV del proveedor falla.
require('node:dns').setServers(['1.1.1.1', '8.8.8.8']);
const mongoose = require('mongoose');
const Product = require('../models/Product');
const pool = require('../config/postgres');
const aplicar = process.argv.includes('--apply');
const ver = v => Number(v?.toString?.() || 0) || 0;
const normalizar = s => String(s || '').trim();
async function ejecutar() {
  if (!process.env.MONGO_URI) throw new Error('Falta MONGO_URI en backend/.env');
  await mongoose.connect(process.env.MONGO_URI);
  const productos = await Product.find({}).lean();
  const preview = { totalMongo: productos.length, existentes: 0, nuevos: 0, conflictoCodigo: 0, sinCodigo: 0, insertados: 0 };
  if (aplicar) {
    await pool.query(`CREATE TABLE IF NOT EXISTS mapa_productos_mongo_pg (
      mongo_id VARCHAR(24) PRIMARY KEY,
      pg_id BIGINT NOT NULL REFERENCES productos(id),
      creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )`);
  }
  for (const p of productos) {
    const mongoId = String(p._id);
    const codigo = normalizar(p.bar_code) || `MONGO-${mongoId}`;
    if (!p.bar_code) preview.sinCodigo++;
    const existing = await pool.query('SELECT id,nombre FROM productos WHERE codigo_barras=$1', [codigo]);
    if (existing.rowCount) {
      if (normalizar(existing.rows[0].nombre).toLowerCase() !== normalizar(p.name).toLowerCase()) {
        preview.conflictoCodigo++;
        console.warn('CONFLICTO, no se vincula:', codigo, p.name, '!=', existing.rows[0].nombre);
        continue;
      }
      preview.existentes++;
      if (aplicar) await pool.query(`INSERT INTO mapa_productos_mongo_pg(mongo_id,pg_id) VALUES($1,$2)
        ON CONFLICT(mongo_id) DO NOTHING`, [mongoId, existing.rows[0].id]);
      continue;
    }
    preview.nuevos++;
    if (!aplicar) continue;
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const catNombre = `Categoria Mongo ${Number(p.category_id) || 1}`;
      const cat = await client.query(`INSERT INTO categorias(nombre) VALUES($1)
        ON CONFLICT(nombre) DO UPDATE SET nombre=EXCLUDED.nombre RETURNING id`, [catNombre]);
      let marcaId = null;
      if (normalizar(p.brand)) {
        const r = await client.query(`INSERT INTO marcas(nombre) VALUES($1)
          ON CONFLICT(nombre) DO UPDATE SET nombre=EXCLUDED.nombre RETURNING id`, [normalizar(p.brand)]);
        marcaId = r.rows[0].id;
      }
      const unidad = ['pza','kg','gr','lt'].includes(p.unit) ? p.unit : 'pza';
      await client.query(`INSERT INTO unidades(codigo,nombre) VALUES($1,$1) ON CONFLICT(codigo) DO NOTHING`, [unidad]);
      const r = await client.query(`INSERT INTO productos(codigo_barras,nombre,descripcion,categoria_id,marca_id,unidad_codigo,
        precio_compra,precio_venta,existencias,stock_minimo,imagen_url)
        VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
        ON CONFLICT(codigo_barras) DO NOTHING RETURNING id`,
        [codigo,p.name || 'Sin nombre',p.description || '',cat.rows[0].id,marcaId,unidad,
          ver(p.purchase_price),ver(p.sale_price),ver(p.stock),ver(p.min_stock),
          /^https:\/\//i.test(normalizar(p.image)) ? p.image : null]);
      if (r.rowCount) {
        await client.query(`INSERT INTO mapa_productos_mongo_pg(mongo_id,pg_id) VALUES($1,$2)
          ON CONFLICT(mongo_id) DO NOTHING`, [mongoId,r.rows[0].id]);
        preview.insertados++;
      }
      await client.query('COMMIT');
    } catch (e) {await client.query('ROLLBACK');throw e;}
    finally {client.release();}
  }
  console.log(JSON.stringify({modo:aplicar?'IMPORTACION':'SIMULACION',...preview},null,2));
  console.log('IMPORTANTE: Las ventas y el stock operativo siguen en MongoDB. NO usar PostgreSQL para cobrar aun.');
}
ejecutar().catch(e=>{console.error(e.message);process.exitCode=1}).finally(async()=>{
  await mongoose.disconnect().catch(()=>{}); await pool.end().catch(()=>{});
});
