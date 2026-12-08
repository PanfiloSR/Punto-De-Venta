import '../services/avisos_temporales.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/cliente_service.dart';
import '../services/caja_pendiente.dart';
import '../utils/producto_identidad.dart';
import 'ventas_screen.dart';

/// Búsqueda por significado con Groq (LLM). Embeddings vectoriales pendientes.
class BusquedaInteligenteScreen extends StatefulWidget {
  const BusquedaInteligenteScreen({super.key});
  @override State<BusquedaInteligenteScreen> createState()=>_BusquedaInteligenteScreenState();
}
class _BusquedaInteligenteScreenState extends State<BusquedaInteligenteScreen> {
  final api=ClienteService();
  final texto=TextEditingController();
  String respuesta='',modo='',error='';
  bool buscando=false;
  List<Map<String,dynamic>> resultados=[];
  Future<void> buscar() async {
    if(texto.text.trim().isEmpty)return;
    setState((){buscando=true;error='';});
    try {
      final r=await api.busquedaPersonal(texto.text.trim());
      if(mounted) {
        setState((){respuesta='${r['respuesta']??''}';modo='${r['modo']??''}';
        resultados=(r['resultados'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();});
      }
    }catch(e){if(mounted)setState(()=>error='$e');}
    finally{if(mounted)setState(()=>buscando=false);}
  }
  Widget imagen(Map<String,dynamic> p){
    final url='${p['image']??''}';
    const fallback=Icon(Icons.inventory_2_outlined,color:Color(0xFF00C0FF),size:30);
    if(url.startsWith('https://'))return Image.network(url,width:54,height:54,fit:BoxFit.contain,errorBuilder:(_,__,___)=>fallback);
    if(url.startsWith('data:image/')){try{return Image.memory(base64Decode(url.split(',').last),width:54,height:54,fit:BoxFit.contain);}catch(_){}}
    return fallback;
  }
  @override void dispose(){texto.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Búsqueda inteligente de productos')),
    body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:980),child:ListView(padding:const EdgeInsets.all(22),children:[
      const Text('Busca por necesidad, presupuesto o significado. Disponible para Administrador y Vendedor.',style:TextStyle(color:Color(0xFF002254))),
      const SizedBox(height:12),TextField(controller:texto,maxLines:1,textInputAction:TextInputAction.search,onSubmitted:(_)=>buscar(),
        decoration:InputDecoration(prefixIcon:IconButton(onPressed:buscar,tooltip:'Buscar por significado',icon:const Icon(Icons.search)),hintText:'Ej. algo económico para preparar la cena',border:const OutlineInputBorder())),
      if(buscando)const LinearProgressIndicator(),
      if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
      if(respuesta.isNotEmpty)...[const SizedBox(height:18),Text(respuesta,style:const TextStyle(fontSize:16)),
        Text('Motor: $modo',style:const TextStyle(color:Colors.blueGrey,fontSize:12)),
        const SizedBox(height:12),...resultados.map((p)=>Card(color:const Color(0xFFE9F1FA),child:ListTile(
          leading:imagen(p),title:Text('${p['name']}'),subtitle:Text('Precio: \$${p['sale_price']} · Disponibles: ${p['stock']}'),
          trailing:IconButton(tooltip:'Añadir a la cuenta de venta',icon:const Icon(Icons.add_shopping_cart),onPressed:(){
            final id = productoId(p);
            if (id == null) return;
            CajaPendiente.agregar(id);
            mostrarAvisoTemporal(context, SnackBar(
      duration: const Duration(seconds: 3),content:Text('${p['name']} añadido a la cuenta.'),
              action:SnackBarAction(label:'VER CUENTA',onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const VentasScreen())))));
          }),
        )))],
    ]))));
}
