const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '..');
function cargar(archivo, deps) {
  const module = {exports:{}};
  vm.runInNewContext(fs.readFileSync(path.join(root, archivo),'utf8'), {
    module, exports:module.exports, require:n=>{if(n in deps)return deps[n];throw Error(n);},
    console, process, Buffer, Set, String, Number, Math, Date, AbortSignal
  }, {filename:archivo});
  return module.exports;
}
function respuesta(){return {codigo:200,status(n){this.codigo=n;return this;},json(v){this.body=v;return this;}};}
function guardas(rol){
  const perfil=rol?{_id:'perfil',role_id:{name:rol}}:null;
  const jwt=cargar('middleware/verificarJWT.js',{
    '../config/firebaseAdmin':{verifyIdToken:async token=>{if(token!=='valido')throw Object.assign(Error('invalid'),{code:'auth/invalid-id-token'});return {uid:'prueba',email:'prueba@example.invalid'};}},
    '../models/User':{findOne:()=>({populate:async()=>perfil})}
  });
  return cargar('middleware/permitirRoles.js',{'./verificarJWT':jwt});
}
async function probar(rol,token,roles){
 const [jwt,guard]=guardas(rol)(...roles); const res=respuesta();
 const req={get:()=>token,body:{rol:'Administrador'}};let permitido=false;
 await jwt(req,res,()=>guard(req,res,()=>{permitido=true;}));return {codigo:res.codigo,permitido};
}
const reportes=['Administrador','Superadministrador','Consultor'];
for(const [nombre,rol,token,esperado] of [
 ['sin token','Administrador','',401],['token inválido','Administrador','Bearer falso',401],
 ['sin perfil',null,'Bearer valido',403],['cliente','Cliente','Bearer valido',403],
 ['vendedor con rol falso en body','Vendedor','Bearer valido',403],['empleado','Empleado','Bearer valido',403],
 ['consultor','Consultor','Bearer valido',200],['administrador','Administrador','Bearer valido',200],
 ['superadministrador','Superadministrador','Bearer valido',200]]){
 test(nombre,async()=>{const r=await probar(rol,token,reportes);assert.equal(r.codigo,esperado);assert.equal(r.permitido,esperado===200);});
}
test('agente y voz: cliente denegado y vendedor permitido',async()=>{
 const roles=['Administrador','Superadministrador','Vendedor','Empleado','Consultor'];
 assert.equal((await probar('Cliente','Bearer valido',roles)).codigo,403);
 assert.equal((await probar('Vendedor','Bearer valido',roles)).codigo,200);
});
test('catálogo público no incluye costos ni proveedores',()=>{
 const a=cargar('services/pgAdaptador.js',{'../config/postgres':{}});
 const p=a.publico({id:1,nombre:'Prueba',precio_compra:5,precio_venta:10,existencias:8,reservado:2,proveedor_nombre:'Privado',proveedor_telefono:'123'});
 assert.equal(p.stock,6);assert.equal(p.sale_price,10);
 for(const k of ['purchase_price','provider_id','provider_name','provider_phone','provider_email','reserved_stock','min_stock'])assert.equal(k in p,false,k);
});
test('las dos rutas de reportes aplican la misma política',()=>{
 for(const archivo of ['routes/pgCorteReportes.routes.js','routes/reportes.routes.js']){
  const s=fs.readFileSync(path.join(root,archivo),'utf8');assert.match(s,/require\('..\/services\/reportesRouter'\)/);
  const shared=fs.readFileSync(path.join(root,'services/reportesRouter.js'),'utf8');assert.match(shared,/router\.use\([^\n]*'Administrador','Superadministrador','Consultor'/);
 }
});
test('proxy FastAPI exige autenticación para catálogo y total',()=>{
 const s=fs.readFileSync(path.join(root,'routes/fastapi.routes.js'),'utf8');
 assert.match(s,/router\.get\("\/productos", \.\.\.lectura/);assert.match(s,/router\.get\("\/productos\/total", \.\.\.lectura/);
});
