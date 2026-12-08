const mongoose = require('mongoose');
const schema = new mongoose.Schema({
  _id: {type: String, required: true},
  latitude: {type: Number, required: true, min: -90, max: 90},
  longitude: {type: Number, required: true, min: -180, max: 180},
  accuracy: {type: Number, required: true, min: 0, max: 50},
  actualizadoPor: {type: String, required: true},
}, {timestamps: true, versionKey: false});
module.exports = mongoose.model('UbicacionTienda', schema, 'configuracion_tienda');
