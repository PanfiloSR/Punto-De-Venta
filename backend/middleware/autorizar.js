// Correspondencia con los roles que ya utiliza el proyecto original.
const nombres = {
  superadministrador: 'administrador', administrador: 'administrador', admin: 'administrador',
  empleado: 'vendedor', vendedor: 'vendedor', consultor: 'consultor', cliente: 'cliente'
};
function rolCanonico(nombre) {
  return nombres[String(nombre || '').trim().toLocaleLowerCase('es')] || null;
}
function autorizar(...permitidos) {
  return (req, res, next) => {
    const rol = rolCanonico(req.user?.rol);
    if (!rol || !permitidos.includes(rol)) {
      return res.status(403).json({ error: 'Tu rol no permite realizar esta operación.' });
    }
    next();
  };
}
module.exports = { autorizar, rolCanonico };
