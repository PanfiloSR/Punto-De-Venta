const mongoose = require('mongoose');

const SaleItemSchema = new mongoose.Schema({
  product_id: { type: String, required: true },
  name: { type: String, required: true },
  price: { type: Number, required: true },
  quantity: { type: Number, required: true },
  total: { type: Number, required: true }
});

const SaleSchema = new mongoose.Schema({
  // Se quita required: true para que no falle si no se envía un ID de usuario desde Flutter
  user_id: { type: String, default: 'ANONIMO' },

  cliente: { type: String, default: 'Público General' },

  // Se añade 'Tarjeta' al enum para coincidir con las opciones del Dropdown de Flutter
  tipoPago: { 
    type: String, 
    enum: ['Efectivo', 'Tarjeta', 'Transferencia'], 
    default: 'Efectivo' 
  },

  // Mantiene los estatus manejados desde la app
  estatus: { 
    type: String, 
    enum: ['Pagado', 'Fiado', 'Apartado'], 
    default: 'Pagado' 
  },

  total: { type: Number, required: true },
  items: [SaleItemSchema]
}, { timestamps: true });

// Apunta explícitamente a la colección 'sales'
module.exports = mongoose.model('Sale', SaleSchema, 'sales');