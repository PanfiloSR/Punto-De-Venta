import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/cliente_service.dart';

/// Asistente para Clientes. Conversaciones persistentes por UID en MongoDB.
class ChatFlotante extends StatefulWidget {
  final void Function(Map<String,dynamic> producto) agregarAlCarrito;
  const ChatFlotante({super.key, required this.agregarAlCarrito});
  @override State<ChatFlotante> createState()=>_ChatFlotanteState();
}
class _ChatFlotanteState extends State<ChatFlotante> {
  final api=ClienteService();
  final entrada=TextEditingController();
  final scroll=ScrollController();
  List<Map<String,dynamic>> mensajes=[];
  bool cargando=true,enviando=false;
  String error='';
  @override void initState(){super.initState();_recuperar();}
  Future<void> _recuperar() async {
    try {final m=await api.historialChat();if(mounted)setState(()=>mensajes=m);}
    catch(e){if(mounted)setState(()=>error='No se pudo cargar el historial: $e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  Future<void> _enviar() async {
    final pregunta=entrada.text.trim();if(pregunta.isEmpty||enviando)return;
    entrada.clear();setState(() {enviando=true;error='';mensajes.add({'rol':'cliente','texto':pregunta});});
    try {
      final r=await api.chat(pregunta);
      final respuesta='${r['respuesta']??'Sin respuesta'}';
      final modo='${r['modo']??''}';
      final productos=(r['resultados'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
      if(mounted)setState(()=>mensajes.add({'rol':'asistente','texto':respuesta,'modo':modo,'productos':productos}));
      await api.guardarChat(pregunta,respuesta,modo,productos);
    }catch(e){if(mounted)setState(()=>error='No fue posible completar o guardar la respuesta: $e');}
    finally{if(mounted)setState(()=>enviando=false);}
    if(scroll.hasClients)scroll.animateTo(scroll.position.maxScrollExtent,duration:const Duration(milliseconds:220),curve:Curves.easeOut);
  }
  Future<void> _limpiar() async {
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Limpiar el chat?'),content:const Text('Se eliminará el historial guardado de esta cuenta.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Limpiar'))]));
    if(ok!=true)return;
    try{await api.limpiarChat();if(mounted)setState(()=>mensajes=[]);}
    catch(e){if(mounted)setState(()=>error='No se pudo limpiar: $e');}
  }
  Widget _imagen(Map<String,dynamic> p){
    final v='${p['image']??''}';
    const fallback=Icon(Icons.inventory_2_outlined,color:Color(0xFF00C0FF));
    if(v.startsWith('https://'))return Image.network(v,width:42,height:42,fit:BoxFit.contain,errorBuilder:(_,__,___)=>fallback);
    if(v.startsWith('data:image/')){try{return Image.memory(base64Decode(v.split(',').last),width:42,height:42,fit:BoxFit.contain,errorBuilder:(_,__,___)=>fallback);}catch(_){}}
    return fallback;
  }
  @override void dispose(){entrada.dispose();scroll.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Column(children:[
    Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),color:const Color(0xFFE9F1FA),child:Row(children:[
      const Icon(Icons.smart_toy_outlined,color:Color(0xFF002254)),const SizedBox(width:8),
      const Expanded(child:Text('Asistente de mi tienda',style:TextStyle(fontWeight:FontWeight.bold,color:Color(0xFF002254)))),
      IconButton(tooltip:'Limpiar conversación',onPressed:_limpiar,icon:const Icon(Icons.delete_sweep_outlined)),
      IconButton(tooltip:'Cerrar chat',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close)),
    ])),
    if(cargando)const LinearProgressIndicator(),
    if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(8),child:Text(error,style:const TextStyle(color:Colors.red,fontSize:12))),
    Expanded(child:ListView(controller:scroll,padding:const EdgeInsets.all(12),children:[
      if(mensajes.isEmpty)const Padding(padding:EdgeInsets.all(14),child:Text('¡Hola! Dime qué necesitas, tu presupuesto o qué deseas preparar. Te sugeriré productos reales de la tienda.')),
      ...mensajes.map((m){
        final cliente=m['rol']=='cliente';
        final sugerencias=(m['productos'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
        return Align(alignment:cliente?Alignment.centerRight:Alignment.centerLeft,child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:390),child:Card(
          color:cliente?const Color(0xFFD3F0FF):const Color(0xFFE9F1FA),elevation:0,
          child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('${m['texto']??''}'),
            if(!cliente && '${m['modo']??''}'.isNotEmpty)Text('Motor: ${m['modo']}',style:const TextStyle(fontSize:10,color:Colors.blueGrey)),
            ...sugerencias.map((p)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,leading:_imagen(p),
              title:Text('${p['name']??'Producto'}',maxLines:2,overflow:TextOverflow.ellipsis),
              subtitle:Text('\$${p['sale_price']??0} · Disp.: ${p['stock']??0}'),
              trailing:IconButton(tooltip:'Añadir a la lista',icon:const Icon(Icons.add_shopping_cart,color:Color(0xFF00AEEF)),
                onPressed:()=>widget.agregarAlCarrito(p)),
            )),
          ])))));
      }),
    ])),
    const Divider(height:1),
    Padding(padding:const EdgeInsets.all(10),child:Row(children:[
      Expanded(child:TextField(controller:entrada,minLines:1,maxLines:3,textInputAction:TextInputAction.send,
        onSubmitted:(_)=>_enviar(),decoration:const InputDecoration(hintText:'¿Qué buscas hoy?',border:OutlineInputBorder(),isDense:true))),
      const SizedBox(width:6),IconButton(tooltip:'Enviar pregunta',onPressed:enviando?null:_enviar,icon:enviando?const SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.send,color:Color(0xFF00B8F6))),
    ])),
  ]);
}
