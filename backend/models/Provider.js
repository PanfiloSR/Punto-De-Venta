const mongoose = require('mongoose');

const ProviderSchema = new mongoose.Schema({
  name: { type: String, required: true },
  contact_name: { type: String },
  email: { type: String },
  phone: { type: String },
}, { timestamps: true });

// Mongoose 7+ eliminó el soporte de middleware con callback `next`.
// Los hooks ahora son síncronos (lanzando un Error) o async/await
// (rechazando una promesa) — ya no reciben `next` como parámetro.
ProviderSchema.pre('validate', function () {
  const tienePhone = this.phone && this.phone.trim().length > 0;
  const tieneEmail = this.email && this.email.trim().length > 0;

  if (!tienePhone && !tieneEmail) {
    throw new Error('El proveedor debe tener al menos un teléfono o un correo de contacto.');
  }
});

module.exports = mongoose.model('Provider', ProviderSchema, 'providers');