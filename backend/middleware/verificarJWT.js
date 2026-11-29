const auth = require('../config/firebaseAdmin');
const User = require('../models/User');

// Nunca confiar en el rol enviado por Flutter ni en un claim no administrado.
module.exports = async function verificarJWT(req, res, next) {
  const authorization = req.get('authorization') || '';
  if (!authorization.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Se requiere un token de Firebase.' });
  }
  try {
    const decoded = await auth.verifyIdToken(authorization.slice(7), true);
    const perfil = await User.findOne({ firebase_uid: decoded.uid }).populate('role_id');
    if (!perfil || !perfil.role_id) {
      return res.status(403).json({ error: 'No existe un perfil con rol asignado para esta cuenta.' });
    }
    req.user = { uid: decoded.uid, email: decoded.email || perfil.email, perfilId: perfil._id,
      rol: perfil.role_id.name, perfil };
    return next();
  } catch (error) {
    if (error.code?.startsWith('auth/')) return res.status(401).json({ error: 'Token inválido o sesión expirada.' });
    return next(error);
  }
};
