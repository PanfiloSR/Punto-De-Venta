const mongoose = require('mongoose');

const ProductSchema = new mongoose.Schema({
  name: { type: String, required: true },

  // Opcional: productos como verduras/granel no siempre tienen marca comercial
  brand: { type: String, default: '' },

  description: { type: String },

  image: { type: String, default: '' },
  reserved_stock: { type: Number, default: 0, min: 0 }, // Unidades preparadas sin entregar.

  // Merma/perecedero -> margen sugerido 20% (F8 del SRS) en vez de 15%
  is_waste_susceptible: { type: Boolean, default: false },

  // Fecha de caducidad necesaria para la pantalla de Alertas (AlertasScreen)
  expiration_date: { type: Date, default: null },

  category_id: { type: Number, default: 1 },

  // Código de barras comercial O código interno autogenerado de 13 dígitos (T1)
  bar_code: { type: String, unique: true, sparse: true },

  sale_price: { type: mongoose.Schema.Types.Decimal128, default: 0 },
  purchase_price: { type: mongoose.Schema.Types.Decimal128, default: 0 },
  stock: { type: mongoose.Schema.Types.Decimal128, default: 0 },
  min_stock: { type: mongoose.Schema.Types.Decimal128, default: 0 },

  unit: { type: String, enum: ['pza', 'kg', 'gr', 'lt'], default: 'pza' },

  // Solo enteros si es 'pza'; decimales permitidos si es kg/gr/lt (T5)
  is_fractional: { type: Boolean, default: false },

  provider_id: { type: mongoose.Schema.Types.ObjectId, ref: 'Provider', default: null },
}, { timestamps: true });

module.exports = mongoose.model('Product', ProductSchema, 'products');