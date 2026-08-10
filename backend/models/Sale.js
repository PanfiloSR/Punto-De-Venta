const mongoose = require('mongoose');
const SaleItemSchema = require('./SaleItem');

const SaleSchema = new mongoose.Schema({
  user_id: {
    type: mongoose.Schema.Types.ObjectId,
    ref: 'User',
    required: true
  },
  cliente: { 
    type: String, 
    default: 'Público General' 
  },
  tipoPago: { 
    type: String, 
    enum: ['Efectivo', 'Fiado', 'Tarjeta'], 
    default: 'Efectivo' 
  },
  total: { 
    type: Number, 
    required: true 
  },
  items: [SaleItemSchema]
}, { timestamps: true });

module.exports = mongoose.model('Sale', SaleSchema, 'sales');