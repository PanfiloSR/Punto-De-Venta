const mongoose = require('mongoose');
const ItemSchema = new mongoose.Schema({
  product_id: {type: mongoose.Schema.Types.ObjectId, ref:'Product', required:true},
  name: {type:String,required:true},
  price: {type:Number,required:true,min:0},
  quantity: {type:Number,required:true,min:0.001},
  subtotal: {type:Number,required:true,min:0}
},{_id:false});
const Schema = new mongoose.Schema({
  client_uid: {type:String,default:'',index:true},
  client_name: {type:String,default:''},
  client_email: {type:String,default:''},
  tipo: {type:String,enum:['Apartado','Fiado'],required:true},
  estatus: {type:String,enum:['Pendiente','Preparado','Entregado','Rechazado','Pagado','Aprobado'],default:'Pendiente'},
  items: {type:[ItemSchema],validate:v=>v.length>0},
  total:{type:Number,required:true},
  nota:{type:String,default:''},
  vendedor_uid:{type:String,default:''},
  venta_id:{type:mongoose.Schema.Types.ObjectId,ref:'Sale',default:null},
  fecha_resolucion:{type:Date,default:null}
},{timestamps:true});
module.exports=mongoose.model('Solicitud',Schema,'solicitudes');
