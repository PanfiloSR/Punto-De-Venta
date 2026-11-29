const User = require('../models/User');
require('../models/Role');
const verificarJWT = require('./verificarJWT');

// Se verifica el rol REAL de MongoDB en cada petición protegida.
function permitirRoles(...rolesPermitidos) {
  const permitidos = new Set(rolesPermitidos.map(r => r.toLowerCase()));
  return [verificarJWT, async (req, res, next) => {
    try {
      const perfil = await User.findOne({ firebase_uid: req.user.uid }).populate('role_id');
      if (!perfil || !perfil.role_id) return res.status(403).json({ error: 'Usuario sin perfil o rol habilitado.' });
      const rol = String(perfil.role_id.name || '').toLowerCase();
      if (!permitidos.has(rol)) return res.status(403).json({ error: 'El rol no permite esta operación.' });
      req.perfil = perfil;
      req.rol = rol;
      next();
    } catch (error) {
      res.status(500).json({ error: 'No se pudo verificar el rol.' });
    }
  }];
}
module.exports = permitirRoles;
