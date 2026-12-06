const verificarJWT = require('./verificarJWT');

// El perfil ya fue consultado en MongoDB por verificarJWT; jamás viene del body.
function permitirRoles(...rolesPermitidos) {
  const permitidos = new Set(rolesPermitidos.map(r => r.trim().toLowerCase()));
  return [verificarJWT, (req, res, next) => {
    const perfil = req.user?.perfil;
    const rol = String(perfil?.role_id?.name || '').trim().toLowerCase();
    if (!perfil || !permitidos.has(rol)) {
      return res.status(403).json({ error: 'El rol no permite esta operación.' });
    }
    req.perfil = perfil;
    req.rol = rol;
    return next();
  }];
}
module.exports = permitirRoles;
