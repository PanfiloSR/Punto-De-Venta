const mongoose = require('mongoose');

const UserSchema = new mongoose.Schema({
  name: { type: String, required: true },
  email: { type: String, required: true, unique: true },

  // Se guarda el UID de Firebase (no una contraseña local) porque
  // la autenticación real ya la resuelve Firebase Auth. Este campo
  // solo enlaza el perfil/rol de la app con la identidad de Firebase.
  firebase_uid: { type: String, required: true, unique: true },

  role_id: { type: mongoose.Schema.Types.ObjectId, ref: 'Role', required: true },
}, { timestamps: true });

module.exports = mongoose.model('User', UserSchema, 'users');