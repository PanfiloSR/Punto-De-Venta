const mongoose = require('mongoose');

const RoleSchema = new mongoose.Schema({
  name: { type: String, required: true, unique: true }, // "Superadministrador", "Empleado"
  permissions: { type: String }, // listado/JSON de módulos habilitados
}, { timestamps: true });

module.exports = mongoose.model('Role', RoleSchema, 'roles');