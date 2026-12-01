require('dotenv').config();
require('node:dns').setServers(['1.1.1.1','8.8.8.8']);
const mongoose=require('mongoose');
const Product=require('../models/Product');
// Índices 0..19 del lote anterior. NO modifica precio, stock ni ventas.
const categorias=[2,2,2,2,2,4,2,5,2,7,7,7,7,3,3,5,6,6,6,2];
(async()=>{
 await mongoose.connect(process.env.MONGO_URI);
 if(mongoose.connection.name!=='punto_de_venta') throw new Error('La conexión no apunta a punto_de_venta');
 let n=0;
 for(let i=0;i<20;i++){
  const r=await Product.updateOne({bar_code:String(7509900000001+i)},{$set:{category_id:categorias[i]}});
  n+=r.modifiedCount;
 }
 console.log('Productos de prueba categorizados:',n);
})().catch(e=>{console.error(e);process.exitCode=1}).finally(()=>mongoose.disconnect());
