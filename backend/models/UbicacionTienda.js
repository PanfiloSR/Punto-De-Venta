const mongoose = require('mongoose');
const schema = new mongoose.Schema({
  _id: {type: String, required: true},
  habilitada: {type: Boolean, default: true},
  latitude: {type: Number, min: -90, max: 90},
  longitude: {type: Number, min: -180, max: 180},
  accuracy: {type: Number, min: 0, max: 50},
  actualizadoPor: {type: String, required: true},
}, {timestamps: true, versionKey: false});
module.exports = mongoose.model('UbicacionTienda', schema, 'configuracion_tienda');
