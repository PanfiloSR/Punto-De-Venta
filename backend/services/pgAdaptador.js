'use strict';
const pool = require('../config/postgres');
const poolQuery = (...args) => pool.query(...args);
const num = x => Number(x ?? 0);
function fail(status, msg) {throw Object.assign(new Error(msg), {status});}
function numericId(str){const s=String(str||'').replace(/^pg:/,'');if(!/^\d+$/.test(s)||Number(s)<1)fail(400,'Identificador de producto inválido.');return s;}
async function mapId(db, source){
 const s=String(source||'');
 if(s.startsWith('pg:')||/^\d+$/.test(s))return numericId(s);
 if(!/^[a-f\d]{24}$/i.test(s))fail(400,'Identificador de producto inválido.');
 const r=await db.query('SELECT pg_id FROM mapa_productos_mongo_pg WHERE mongo_id=$1',[s]);
 if(!r.rows.length)fail(404,'Producto anterior sin correspondencia en PostgreSQL.');
 return String(r.rows[0].pg_id);
}
async function convertItems(db,items){
 if(!Array.isArray(items)||items.length===0||items.length>100)fail(400,'Productos inválidos.');
 const mapped=[];
 for(const x of items){
  const q=Number(x.quantity ?? x.cantidad);
  if(!Number.isFinite(q)||q<=0||q>10000||Math.abs(q*1000-Math.round(q*1000))>1e-7)fail(400,'Cantidad inválida.');
  mapped.push({producto_id:await mapId(db,x.producto_id??x.product_id??x.id),cantidad:q});
 }
 return mapped;
}
const SELECT=`SELECT p.*,COALESCE(c.nombre,'') AS categoria,COALESCE(m.nombre,'') AS marca,
 prov.mongo_id AS proveedor_mongo_id, prov.nombre AS proveedor_nombre,
 prov.telefono AS proveedor_telefono, prov.correo AS proveedor_correo
 FROM productos p LEFT JOIN categorias c ON c.id=p.categoria_id LEFT JOIN marcas m ON m.id=p.marca_id
 LEFT JOIN proveedores_catalogo_pg prov ON prov.id=p.proveedor_catalogo_id`;
function producto(p){return {
 _id:`pg:${p.id}`,id:`pg:${p.id}`,postgres_id:num(p.id),name:p.nombre,brand:p.marca||'',description:p.descripcion||'',
 image:p.imagen_url||'',bar_code:p.codigo_barras||'',sale_price:num(p.precio_venta),purchase_price:num(p.precio_compra),
 stock:num(p.existencias),reserved_stock:num(p.reservado),min_stock:num(p.stock_minimo),
 unit:p.unidad_codigo||'pza',is_fractional:p.unidad_codigo!=='pza',category_id:num(p.categoria_id),categoria:p.categoria||'',
 provider_id:p.proveedor_mongo_id||null,provider_name:p.proveedor_nombre||'',
 provider_phone:p.proveedor_telefono||'',provider_email:p.proveedor_correo||'',
 expiration_date:p.fecha_caducidad ? (p.fecha_caducidad instanceof Date ? p.fecha_caducidad.toISOString().slice(0,10) : String(p.fecha_caducidad).slice(0,10)) : null,
 is_waste_susceptible:p.susceptible_merma===true,createdAt:p.creado_en,updatedAt:p.actualizado_en,
 disponible:num(p.existencias)-num(p.reservado)>0,stock_fisico:num(p.existencias)
};}
// Lista explícita: no exponer costos ni contactos de proveedores al público.
function publico(p){const o=producto(p);return {
 _id:o._id,id:o.id,postgres_id:o.postgres_id,name:o.name,brand:o.brand,
 description:o.description,image:o.image,bar_code:o.bar_code,sale_price:o.sale_price,
 stock:Math.max(0,o.stock-o.reserved_stock),stock_fisico:o.stock,unit:o.unit,
 is_fractional:o.is_fractional,category_id:o.category_id,
 disponible:o.stock>o.reserved_stock,categoria:p.categoria||'Otros'
};}
async function productos(db=poolQuery, opts={}){
 const q=String(opts.q||'').slice(0,100);const cat=opts.cat?Number(opts.cat):null;
 const r=await db(`${SELECT} WHERE p.activo=TRUE AND ($1::text='' OR p.nombre ILIKE '%'||$1||'%' OR m.nombre ILIKE '%'||$1||'%' OR p.codigo_barras ILIKE '%'||$1||'%') AND ($2::bigint IS NULL OR p.categoria_id=$2) ORDER BY p.nombre LIMIT 1000`,[q,cat]);
 return r.rows;
}
async function productoPorId(db,id){const n=await mapId(db,id);const r=await db.query(`${SELECT} WHERE p.id=$1 AND p.activo=TRUE`,[n]);if(!r.rowCount)fail(404,'Producto no encontrado.');return r.rows[0];}
function error(res,e){console.error('[PG corte]',e.message);return res.status(e.status||500).json({error:e.status?e.message:'No fue posible completar la operación PostgreSQL.'});}
async function transaccion(res,fn,status=200){const db=await pool.connect();let started=false;try{await db.query('BEGIN');started=true;const r=await fn(db);await db.query('COMMIT');started=false;return res.status(status).json(r);}catch(e){if(started)await db.query('ROLLBACK').catch(()=>{});return error(res,e);}finally{db.release();}}
module.exports={pool,num,fail,numericId,mapId,convertItems,SELECT,producto,publico,productos,productoPorId,error,transaccion};
