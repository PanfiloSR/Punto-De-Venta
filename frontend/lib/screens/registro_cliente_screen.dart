import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/cliente_service.dart';
import 'cliente_screen.dart';

class RegistroClienteScreen extends StatefulWidget {
 const RegistroClienteScreen({super.key});
 @override State<RegistroClienteScreen> createState()=>_RegistroClienteScreenState();
}
class _RegistroClienteScreenState extends State<RegistroClienteScreen> {
 final nombre=TextEditingController(),email=TextEditingController(),password=TextEditingController();
 bool cargando=false;String error='';
 @override void dispose(){nombre.dispose();email.dispose();password.dispose();super.dispose();}
 Future<void> _registrar() async {
  if(nombre.text.trim().isEmpty||!email.text.contains('@')||password.text.length<6){setState(()=>error='Ingresa nombre, correo y contraseña de al menos 6 caracteres.');return;}
  setState((){cargando=true;error='';});
  try {
   // Si Firebase ya creó la cuenta en un intento anterior, inicia sesión
   // y completa el perfil pendiente en MongoDB sin duplicar el usuario.
   try {
     await FirebaseAuth.instance.createUserWithEmailAndPassword(
       email: email.text.trim(), password: password.text);
   } on FirebaseAuthException catch (e) {
     if (e.code != 'email-already-in-use') rethrow;
     await FirebaseAuth.instance.signInWithEmailAndPassword(
       email: email.text.trim(), password: password.text);
   }
   await ClienteService().registrar(nombre.text.trim());
   if(!mounted)return;
   Navigator.pushAndRemoveUntil(context,MaterialPageRoute(builder:(_)=>const ClienteScreen()),(_)=>false);
  }catch(e){if(mounted)setState(()=>error='No se pudo registrar: $e');}
  finally{if(mounted)setState(()=>cargando=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Crear cuenta de cliente')),
  body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:460),child:ListView(padding:const EdgeInsets.all(22),children:[
   const Icon(Icons.storefront,color:Color(0xFF00B9F4),size:55),
   const SizedBox(height:16),const Text('Consulta los productos y pregunta al asistente',textAlign:TextAlign.center,style:TextStyle(fontWeight:FontWeight.w700,fontSize:18)),
   const SizedBox(height:22),TextField(controller:nombre,decoration:const InputDecoration(labelText:'Nombre',border:OutlineInputBorder())),
   const SizedBox(height:12),TextField(controller:email,keyboardType:TextInputType.emailAddress,decoration:const InputDecoration(labelText:'Correo',border:OutlineInputBorder())),
   const SizedBox(height:12),TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'Contraseña (mín. 6 caracteres)',border:OutlineInputBorder())),
   if(error.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(error,style:const TextStyle(color:Colors.red))),
   const SizedBox(height:22),ElevatedButton(onPressed:cargando?null:_registrar,child:Text(cargando?'Creando cuenta...':'Registrarme como cliente')),
  ]))));
}
