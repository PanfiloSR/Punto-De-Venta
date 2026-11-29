'use strict';
const express=require('express');const router=express.Router();const A=require('../services/pgAdaptador');const auth=require('../middleware/permitirRoles');
router.post('/busqueda-personal',...auth('Administrador','Superadministrador','Vendedor','Empleado'),async(req,res)=>{
 try{
 const pregunta=String(req.body?.pregunta||'').trim().slice(0,250);if(pregunta.length<2)return res.status(400).json({error:'Escribe un producto.'});
 const catalogo=(await A.productos((...args)=>A.pool.query(...args))).map(p=>({id:`pg:${p.id}`,nombre:p.nombre,marca:p.marca||'',descripcion:String(p.descripcion||'').slice(0,90),precio:A.num(p.precio_venta),disponibles:A.num(p.existencias)-A.num(p.reservado)}));
 let ids=[],respuesta='Coincidencias del catálogo';
 if(process.env.GROQ_API_KEY){
  const groq=await fetch('https://api.groq.com/openai/v1/chat/completions',{method:'POST',headers:{Authorization:`Bearer ${process.env.GROQ_API_KEY}`,'Content-Type':'application/json'},body:JSON.stringify({model:process.env.GROQ_MODEL||'openai/gpt-oss-120b',temperature:0.1,max_completion_tokens:1000,reasoning_effort:'low',response_format:{type:'json_object'},messages:[{role:'system',content:'Busca productos del catálogo. Responde solo JSON con respuesta y producto_ids. No inventes datos.'},{role:'user',content:JSON.stringify({pregunta,catalogo})}]}),signal:AbortSignal.timeout(30000)});
  if(groq.ok){const data=await groq.json();const p=JSON.parse(data.choices?.[0]?.message?.content||'{}');ids=Array.isArray(p.producto_ids)?p.producto_ids.map(String):[];respuesta=String(p.respuesta||respuesta).slice(0,1200);}
 }
 const map=new Map(catalogo.map(x=>[x.id,x]));const resultado=ids.map(id=>map.get(id)).filter(Boolean).slice(0,8);
 if(!resultado.length){const palabras=pregunta.toLowerCase().split(/\s+/).filter(x=>x.length>2);resultado.push(...catalogo.filter(x=>palabras.some(w=>(x.nombre+' '+x.marca+' '+x.descripcion).toLowerCase().includes(w))).slice(0,8));}
 const productos=resultado.map(x=>({id:x.id,name:x.nombre,brand:x.marca,sale_price:x.precio,stock:x.disponibles,image:''}));
 return res.json({respuesta,modo:'Groq / búsqueda contextual PostgreSQL',resultados:productos});
 }catch(e){A.error(res,e);}
});
module.exports=router;
