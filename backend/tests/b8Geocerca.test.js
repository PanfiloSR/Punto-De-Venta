const test=require('node:test');
const assert=require('node:assert/strict');
const {validarGeocerca}=require('../middleware/verificarGeocerca');
const env={STORE_LATITUDE:'20',STORE_LONGITUDE:'-99'};
const now=Date.now();
const p={latitude:20,longitude:-99,accuracy:10,timestamp:new Date(now).toISOString(),mocked:false};
test('dentro del radio',()=>assert.equal(validarGeocerca(p,env,now),null));
test('fuera del radio',()=>assert.equal(validarGeocerca({...p,latitude:20.002},env,now).status,403));
test('precisión insuficiente',()=>assert.equal(validarGeocerca({...p,accuracy:51},env,now).status,403));
test('ubicación simulada',()=>assert.equal(validarGeocerca({...p,mocked:true},env,now).status,403));
test('ubicación antigua',()=>assert.equal(validarGeocerca({...p,timestamp:new Date(now-180000).toISOString()},env,now).status,403));
test('web sin ubicación permitido',()=>assert.equal(validarGeocerca(undefined,env,now),null));
test('modo obligatorio rechaza omisión',()=>assert.equal(validarGeocerca(undefined,{...env,GEOCERCA_OBLIGATORIA:'true'},now).status,403));
test('sin configuración',()=>assert.equal(validarGeocerca(p,{},now).status,503));
test('coordenadas no numéricas',()=>assert.equal(validarGeocerca({...p,latitude:'20'},env,now).status,403));

const {crearServicio,crearHandlers}=require('../services/geocercaConfig');
const {crearMiddleware}=require('../middleware/verificarGeocerca');
function modeloFalso(){
  let doc=null;
  return {findById:()=>({lean:async()=>doc}),
    findOneAndUpdate:async(filter,update,opts)=>{assert.equal(filter._id,'geocerca');assert.equal(opts.upsert,true);doc={...update.$set,updatedAt:new Date()};return doc;}};
}
function respuesta(){return {codigo:200,status(n){this.codigo=n;return this;},json(v){this.body=v;return this;}};}
const usuario=rol=>({uid:'prueba',perfil:{role_id:{name:rol}}});
test('configuración inicial sin coordenadas',async()=>{
  assert.equal(await crearServicio(modeloFalso(),{}).obtener(),null);
});
test('la ubicación guardada tiene prioridad y persiste entre instancias',async()=>{
  const model=modeloFalso();const svc=crearServicio(model,env);
  assert.equal((await svc.obtener()).latitude,20);
  await svc.guardar({...p,latitude:21},'admin');
  const otro=crearServicio(model,env);
  assert.equal((await otro.obtener()).latitude,21);
  assert.equal((await otro.obtener()).radio,100);
  await otro.guardar({...p,latitude:22},'admin');
  assert.equal((await svc.obtener()).latitude,22);
});
test('vendedor no puede cambiar ubicación aunque declare rol admin',async()=>{
  const svc=crearServicio(modeloFalso(),{});const res=respuesta();
  await crearHandlers(svc).guardar({user:usuario('Vendedor'),body:{...p,rol:'Administrador'}},res,e=>{throw e;});
  assert.equal(res.codigo,403);assert.equal(await svc.obtener(),null);
});
test('administrador y superadministrador pueden cambiar ubicación',async()=>{
  const svc=crearServicio(modeloFalso(),{});const handler=crearHandlers(svc);
  for(const rol of ['Administrador','Superadministrador']){
    const res=respuesta();await handler.guardar({user:usuario(rol),body:{...p,timestamp:new Date().toISOString()}},res,e=>{throw e;});
    assert.equal(res.codigo,200);assert.equal(res.body.latitude,20);
  }
});
test('rechaza ubicación simulada del administrador',async()=>{
  const svc=crearServicio(modeloFalso(),{});const res=respuesta();
  await crearHandlers(svc).guardar({user:usuario('Administrador'),body:{...p,mocked:true}},res,e=>{throw e;});
  assert.equal(res.codigo,400);assert.equal(await svc.obtener(),null);
});
test('cobro usa la nueva ubicación sin reiniciar',async()=>{
  const svc=crearServicio(modeloFalso(),env);const middleware=crearMiddleware(svc);
  const probar=async ubicacion=>{const res=respuesta();let permitido=false;await middleware({body:{ubicacion}},res,()=>{permitido=true;});return {permitido,codigo:res.codigo};};
  const nueva={...p,latitude:21,timestamp:new Date().toISOString()};
  assert.equal((await probar(p)).permitido,true);
  await svc.guardar(nueva,'admin');
  assert.equal((await probar(p)).codigo,403);
  assert.equal((await probar(nueva)).permitido,true);
});
test('error de almacenamiento bloquea el cobro con ubicación',async()=>{
  const res=respuesta();await crearMiddleware({obtener:async()=>{throw Error('db');}})({body:{ubicacion:p}},res,()=>assert.fail('No debe permitir cobro'));
  assert.equal(res.codigo,503);
});
test('rutas de configuración requieren autenticación y roles',()=>{
  const s=require('node:fs').readFileSync(require('node:path').join(__dirname,'../routes/usuarios.routes.js'),'utf8');
  assert.match(s,/router\.put\('\/geocerca', \.\.\.permitirRoles\('Administrador','Superadministrador'\)/);
  assert.match(s,/router\.get\('\/geocerca', \.\.\.permitirRoles\('Administrador','Superadministrador','Vendedor','Empleado'\)/);
});
