const mongoose = require('mongoose');

const SaleItemSchema = new mongoose.Schema({
  product_id: { 
    type: mongoose.Schema.Types.ObjectId, 
    ref: 'Product', 
    required: true 
  },
  nombre: { 
    type: String, 
    required: true 
  },
  precio: { 
    type: Number, 
    required: true 
  },
  cantidad: { 
    type: Number, 
    required: true, 
    default: 1 
  }
}, { _id: false });

module.exports = SaleItemSchema;