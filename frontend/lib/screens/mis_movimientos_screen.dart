import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/cliente_service.dart';

class MisMovimientosScreen extends StatefulWidget {
  const MisMovimientosScreen({super.key});
  @override State<MisMovimientosScreen> createState()=>_MisMovimientosScreenState();
}
class _MisMovimientosScreenState extends State<MisMovimientosScreen> {
  final api=ClienteService();
  List<Map<String,dynamic>> solicitudes=[],compras=[];
  bool cargando=true;String error='';
  @override void initState(){super.initState();_cargar();}
  Future<void> _cargar() async {
    try{
      final ss=await api.misSolicitudes();final cc=await api.misCompras();
      if(mounted)setState((){solicitudes=ss;compras=cc;error='';});
    }catch(e){if(mounted)setState(()=>error='$e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Mi cuenta'),actions:[IconButton(onPressed:_cargar,icon:const Icon(Icons.refresh))]),
    body:cargando?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
      ListTile(leading:const CircleAvatar(child:Icon(Icons.person)),title:Text(FirebaseAuth.instance.currentUser?.email??'Cliente'),subtitle:const Text('Perfil del cliente')),
      if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
      const SizedBox(height:18),const Text('Mis solicitudes de apartado y fiado',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Color(0xFF002254))),
      if(solicitudes.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No has enviado solicitudes.')),
      ...solicitudes.map((x)=>Card(child:ListTile(title:Text('${x['tipo']} · ${x['estatus']}'),
        subtitle:Text((x['items'] as List? ?? []).map((i)=>'${i['name']} × ${i['quantity']}').join(', ')),
        trailing:Text('\$${x['total']}')))),
      const SizedBox(height:18),const Text('Mis compras y ventas pendientes',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Color(0xFF002254))),
      if(compras.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('Aún no tienes compras registradas con tu cuenta.')),
      ...compras.map((x)=>Card(child:ListTile(title:Text('Venta · ${x['estatus']}'),
        subtitle:Text((x['items'] as List? ?? []).map((i)=>'${i['name']} × ${i['quantity']}').join(', ')),
        trailing:Text('\$${x['total']}')))),
    ]),
  );
}
