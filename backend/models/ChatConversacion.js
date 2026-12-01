const mongoose = require('mongoose');
const Mensaje = new mongoose.Schema({
  rol: { type:String, enum:['cliente','asistente'], required:true },
  texto: { type:String, required:true, maxlength:1800 },
  modo: { type:String, default:'' },
  productos: { type:[mongoose.Schema.Types.Mixed], default:[] },
  fecha: { type:Date, default:Date.now }
},{_id:false});
const Schema = new mongoose.Schema({
  uid:{type:String,required:true,unique:true,index:true},
  mensajes:{type:[Mensaje],default:[]}
},{timestamps:true});
module.exports=mongoose.model('ChatConversacion',Schema,'chat_conversaciones');
