'use strict';
const express=require('express');const router=express.Router();
const permitirRoles=require('../middleware/permitirRoles');
const A=require('../services/pgAdaptador');
const B3=require('../services/b3CamposProducto');
const {resolverProveedor}=require('../services/b3ProveedorPg');
const read=permitirRoles('Administrador','Superadministrador','Vendedor','Empleado','Consultor');
const admin=permitirRoles('Administrador','Superadministrador');
const personal=permitirRoles('Administrador','Superadministrador','Vendedor','Empleado');
const imgValid=s=>s==null||s===''||(typeof s==='string'&&(/^https:\/\/[^\s]+$/i.test(s)&&s.length<=2048||/^data:image\/(png|jpeg|webp);base64,/.test(s)&&Buffer.byteLength(s.split(',')[1]||'','base64')<=350*1024));
async function marca(db,name){if(!name)return null;const r=await db.query('INSERT INTO marcas(nombre) VALUES($1) ON CONFLICT(nombre) DO UPDATE SET nombre=EXCLUDED.nombre RETURNING id',[String(name).slice(0,120)]);return r.rows[0].id;}
function bodyValido(b){if(!String(b.name||'').trim())A.fail(400,'Nombre obligatorio.');if(!imgValid(b.image))A.fail(400,'Imagen inválida.');for(const k of ['sale_price','purchase_price','stock','min_stock']){const v=Number(b[k]??0);if(!Number.isFinite(v)||v<0)A.fail(400,`${k} inválido.`);}if(b.unit&&!['pza','kg','gr','lt'].includes(b.unit))A.fail(400,'Unidad inválida.');}
router.get('/',...read,async(req,res)=>{try{res.json((await A.productos((...args)=>A.pool.query(...args))).map(A.producto));}catch(e){A.error(res,e);}});
router.get('/categorias',...read,async(req,res)=>{
 try { const r=await A.pool.query('SELECT id,nombre FROM public.categorias ORDER BY id');
 res.json(r.rows); } catch(e){A.error(res,e);}
});
router.get('/:id',...read,async(req,res)=>{try{const row=await A.productoPorId(A.pool,req.params.id);res.json(A.producto(row));}catch(e){A.error(res,e);}});
router.post('/',...admin,(req,res)=>A.transaccion(res,async(db)=>{
 const b=req.body||{};bodyValido(b);const m=await marca(db,b.brand);
 const fecha=B3.fechaCaducidad(b.expiration_date),merma=B3.susceptibleMerma(b.is_waste_susceptible);
 const proveedor=await resolverProveedor(db,b.provider_id);
 const codigo=String(b.bar_code||`PDV-${require('crypto').randomUUID()}`).slice(0,32);
 const r=await db.query(`INSERT INTO productos(codigo_barras,nombre,descripcion,categoria_id,marca_id,unidad_codigo,precio_compra,precio_venta,existencias,stock_minimo,imagen_url,activo,fecha_caducidad,susceptible_merma,proveedor_catalogo_id)
 VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,TRUE,$12,$13,$14) RETURNING id`,[codigo,String(b.name).slice(0,180),String(b.description||''),Number(b.category_id||1),m,b.unit||'pza',b.purchase_price||0,b.sale_price||0,b.stock||0,b.min_stock||0,b.image||'',fecha,merma,proveedor]);
 const row=await A.productoPorId(db,r.rows[0].id);return {mensaje:'Producto creado',producto:A.producto(row)};
},201));
router.put('/:id',...admin,(req,res)=>A.transaccion(res,async(db)=>{
 const b=req.body||{};const id=await A.mapId(db,req.params.id);
 const old=await db.query('SELECT * FROM productos WHERE id=$1 FOR UPDATE',[id]);if(!old.rowCount)A.fail(404,'Producto no encontrado.');
 const prev=old.rows[0],n=Number(b.stock??prev.existencias),reservado=Number(prev.reservado);
 if(!Number.isFinite(n)||n<reservado)A.fail(409,'No puedes dejar existencias inferiores a las unidades reservadas.');
 const name=String(b.name??prev.nombre).trim();if(!name)A.fail(400,'Nombre obligatorio.');if(!imgValid(b.image))A.fail(400,'Imagen inválida.');
 for(const v of [b.sale_price,b.purchase_price,b.min_stock])if(v!==undefined&&(!Number.isFinite(Number(v))||Number(v)<0))A.fail(400,'Precio o stock mínimo inválido.');
 const mid=b.brand!==undefined?await marca(db,b.brand):prev.marca_id;
 const fecha=B3.fechaCaducidad(b.expiration_date,prev.fecha_caducidad),merma=B3.susceptibleMerma(b.is_waste_susceptible,prev.susceptible_merma);
 const proveedor=await resolverProveedor(db,b.provider_id,prev.proveedor_catalogo_id);
 const r=await db.query(`UPDATE productos SET nombre=$2,descripcion=$3,categoria_id=$4,marca_id=$5,unidad_codigo=$6,precio_compra=$7,precio_venta=$8,existencias=$9,stock_minimo=$10,imagen_url=$11,codigo_barras=$12,fecha_caducidad=$13,susceptible_merma=$14,proveedor_catalogo_id=$15,actualizado_en=NOW() WHERE id=$1 RETURNING id`,
 [id,name,b.description??prev.descripcion,Number(b.category_id??prev.categoria_id),mid,b.unit??prev.unidad_codigo,b.purchase_price??prev.precio_compra,b.sale_price??prev.precio_venta,n,b.min_stock??prev.stock_minimo,b.image??prev.imagen_url,b.bar_code??prev.codigo_barras,fecha,merma,proveedor]);
 if(Number(prev.existencias)!==n)await db.query(`INSERT INTO movimientos_inventario_pg(producto_id,tipo,delta_stock,referencia)VALUES($1,'AJUSTE',$2,$3)`,[id,n-Number(prev.existencias),`AJUSTE:${Date.now()}`]);
 return {mensaje:'Producto actualizado',producto:A.producto(await A.productoPorId(db,r.rows[0].id))};
}));
// No permitir descuentos manuales que no creen venta con folio.
router.patch('/:id/vender',...personal,(req,res)=>res.status(409).json({error:'Registra la operación desde Caja; el inventario debe descontarse junto con la venta.'}));
router.delete('/:id',...admin,(req,res)=>A.transaccion(res,async(db)=>{
 const id=await A.mapId(db,req.params.id);const p=await db.query('SELECT reservado FROM productos WHERE id=$1 FOR UPDATE',[id]);
 if(!p.rowCount)A.fail(404,'Producto no encontrado.');if(Number(p.rows[0].reservado)>0)A.fail(409,'No puedes desactivar un producto reservado.');
 await db.query('UPDATE productos SET activo=FALSE WHERE id=$1',[id]);return {mensaje:'Producto desactivado correctamente'};
}));
module.exports=router;
