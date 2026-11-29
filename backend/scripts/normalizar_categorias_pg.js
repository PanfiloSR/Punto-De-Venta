'use strict';
/** Corrige únicamente categorías del catálogo PostgreSQL, no toca cantidades, ventas o reservas. */
require('dotenv').config({quiet:true});
const pool=require('../config/postgres');
const aplicar=process.argv.includes('--apply');
const oficiales=[
 'Abarrotes','Bebidas','Lácteos','Botanas y galletas','Limpieza e higiene',
 'Enlatados y salsas','Dulces y chocolates','Panadería y desayuno','Mascotas','Desechables y papelería'
];
// Correspondencia exacta de los 20 códigos del script inicial de MongoDB.
const inicial=[
 'Abarrotes','Abarrotes','Abarrotes','Abarrotes','Abarrotes',
 'Lácteos','Abarrotes','Botanas y galletas','Abarrotes','Enlatados y salsas',
 'Enlatados y salsas','Enlatados y salsas','Enlatados y salsas','Bebidas','Bebidas',
 'Botanas y galletas','Limpieza e higiene','Limpieza e higiene','Limpieza e higiene','Panadería y desayuno'
];
function arreglarTexto(s){
 let v=String(s||'');
 if(/[ÃÂ]/.test(v)){
   for(let n=0;n<2;n++){
     const r=Buffer.from(v,'latin1').toString('utf8');
     if(!r.includes('�')&&r!==v)v=r;else break;
   }
 }
 return v;
}
function inferir(s){
 const t=arreglarTexto(s).toLowerCase();
 if(/papel|servilleta|vaso desechable|bolsa biodegradable|plato desechable/.test(t))return 'Desechables y papelería';
 if(/perro|gato|croqueta|mascota/.test(t))return 'Mascotas';
 if(/jab[oó]n|detergente|limpiador|cloro|suavizante|shampoo|pasta dental|higi[eé]nico|desodorante/.test(t))return 'Limpieza e higiene';
 if(/sardina|at[uú]n|mayonesa|salsa|enlatad|chile en conserva/.test(t))return 'Enlatados y salsas';
 if(/galleta|papas fritas|botana|totopo|cacahuate/.test(t))return 'Botanas y galletas';
 if(/refresco|agua natural|jugo|bebida|n[eé]ctar/.test(t))return 'Bebidas';
 if(/leche|yogur|queso|mantequilla|crema|margarina/.test(t))return 'Lácteos';
 if(/chocolate|caramelo|gomita|dulce|paleta/.test(t))return 'Dulces y chocolates';
 if(/pan |panqu[eé]|panader|huevo|cereal/.test(t))return 'Panadería y desayuno';
 return 'Abarrotes';
}
async function main(){
 const db=await pool.connect();
 let tx=false;
 try{
  await db.query('BEGIN');tx=true;
  const prev=await db.query(`SELECT p.id,p.nombre,p.codigo_barras,p.categoria_id,c.nombre AS categoria FROM productos p JOIN categorias c ON c.id=p.categoria_id ORDER BY p.id`);
  const cats=await db.query('SELECT id,nombre FROM categorias ORDER BY id');
  const catMap=new Map(cats.rows.map(x=>[arreglarTexto(x.nombre),String(x.id)]));
  const acciones=[];
  for(const p of prev.rows){
    const cat=arreglarTexto(p.categoria);
    let destino;
    if(/^Categoria Mongo \d+$/i.test(cat)){
      const code=Number(p.codigo_barras);
      const idx=code-7509900000001;
      destino=Number.isInteger(idx)&&idx>=0&&idx<inicial.length?inicial[idx]:inferir(p.nombre);
    } else if(oficiales.includes(cat)&&cat!==p.categoria) destino=cat;
    if(destino)acciones.push({id:p.id,producto:p.nombre,anterior:p.categoria,nueva:destino});
  }
  console.log(JSON.stringify({modo:aplicar?'APLICAR':'SIMULACION',totalProductos:prev.rowCount,correcciones:acciones.length,ejemplos:acciones.slice(0,12)},null,2));
  if(aplicar){
   for(const name of oficiales){
     if(!catMap.has(name)){
      const r=await db.query('INSERT INTO categorias(nombre) VALUES($1) ON CONFLICT(nombre) DO UPDATE SET nombre=EXCLUDED.nombre RETURNING id',[name]);
      catMap.set(name,String(r.rows[0].id));
     }
   }
   for(const a of acciones)await db.query('UPDATE productos SET categoria_id=$1,actualizado_en=NOW() WHERE id=$2',[catMap.get(a.nueva),a.id]);
   // Borra únicamente etiquetas temporales ya vacías; nunca productos.
   await db.query(`DELETE FROM categorias c WHERE c.nombre ~ '^Categoria Mongo [0-9]+$' AND NOT EXISTS(SELECT 1 FROM productos p WHERE p.categoria_id=c.id)`);
   // Elimina alias mojibake ya vacíos; categorías personalizadas se conservan.
   for(const c of cats.rows){
    if(c.nombre!==arreglarTexto(c.nombre)&&oficiales.includes(arreglarTexto(c.nombre))){
      await db.query('DELETE FROM categorias WHERE id=$1 AND NOT EXISTS(SELECT 1 FROM productos WHERE categoria_id=$1)',[c.id]);
    }
   }
   await db.query('COMMIT');tx=false;
   console.log('CATÁLOGO CORREGIDO. No se modificaron stock, precios, ventas ni reservas.');
  }else {await db.query('ROLLBACK');tx=false;console.log('Simulación: no se modificaron datos. Ejecuta con --apply para aplicar.');}
 }catch(e){if(tx)await db.query('ROLLBACK').catch(()=>{});throw e;}
 finally{db.release();}
}
main().catch(e=>{console.error('ERROR:',e.message);process.exitCode=1}).finally(()=>pool.end());
