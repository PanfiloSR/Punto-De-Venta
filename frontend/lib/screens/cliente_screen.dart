import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/cliente_service.dart';
import 'tienda_publica_screen.dart';
import 'mis_movimientos_screen.dart';
import 'chat_flotante.dart';
import '../utils/texto_legible.dart';
import '../widgets/tarjeta_catalogo.dart';

class ClienteScreen extends StatefulWidget {
  const ClienteScreen({super.key});
  @override State<ClienteScreen> createState()=>_ClienteScreenState();
}
class _ClienteScreenState extends State<ClienteScreen> {
  final api=ClienteService();
  final buscador=TextEditingController();
  final pregunta=TextEditingController();
  List<Map<String,dynamic>> productos=[];
  List<Map<String,dynamic>> categorias=[];
  List<Map<String,dynamic>> sugerencias=[];
  List<Map<String,dynamic>> masVendidos=[];
  int? categoria;
  bool cargando=true, buscando=false, cuadricula=true;
  final Map<String,int> carrito={};
  final Map<String,Map<String,dynamic>> seleccionados={};
  String respuesta='', modo='', error='';
  @override void initState(){super.initState();_inicio();}
  Future<void> _inicio() async {
    try {
      final cats=await api.categorias();
      final populares=await api.destacados();
      if(mounted) setState((){categorias=cats;masVendidos=populares;});
      await _cargar();
    } catch(e) {if(mounted)setState((){error='No se pudo conectar con el catálogo: $e';cargando=false;});}
  }
  Future<void> _cargar() async {
    setState(()=>cargando=true);
    try {final datos=await api.catalogo(categoria:categoria,buscar:buscador.text);
      if(mounted)setState((){productos=datos;error='';});
    }catch(e){if(mounted)setState(()=>error='Error consultando productos: $e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  Future<void> _consultar() async {
    if(pregunta.text.trim().isEmpty)return;
    setState(()=>buscando=true);
    try {final r=await api.chat(pregunta.text.trim());
      if(mounted) {
        setState((){
        respuesta=(r['respuesta']??'').toString();modo=(r['modo']??'').toString();
        sugerencias=(r['resultados'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
      });
      }
    }catch(e){if(mounted)setState(()=>respuesta='No se pudo consultar el asistente: $e');}
    finally{if(mounted)setState(()=>buscando=false);}
  }
  @override void dispose(){buscador.dispose();pregunta.dispose();super.dispose();}
  Widget _foto(Map<String, dynamic> p, {double alto = 86}) {
    final valor = p['image']?.toString() ?? '';
    final placeholder = Container(
      height: alto, width: double.infinity,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
      child: const Icon(Icons.local_grocery_store_outlined, size: 62, color: Color(0xFF00C0FF)),
    );
    if (valor.isEmpty) return placeholder;
    if (valor.startsWith('data:image/')) {
      try {
        return ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(
          base64Decode(valor.substring(valor.indexOf(',') + 1)),
          height: alto, width: double.infinity, fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => placeholder));
      } catch (_) { return placeholder; }
    }
    if (valor.startsWith('https://')) {
      return ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(
        valor, height: alto, width: double.infinity, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => placeholder));
    }
    return placeholder;
  }
  void _agregarCarrito(Map<String,dynamic> p,int cantidad){
    final id='${p['id']}';
    final stock=double.tryParse('${p['stock']}')??0;
    final actual=carrito[id]??0;
    if(cantidad<=0||actual+cantidad>stock){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      duration: Duration(seconds: 3),content:Text('Cantidad no válida o sin existencias suficientes.')));
      return;
    }
    setState((){carrito[id]=actual+cantidad;seleccionados[id]=p;});
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      duration: Duration(seconds: 3),content:Text('Producto agregado a la lista.')));
  }
  void _detalle(Map<String,dynamic> p){
    int cantidad=1;
    final stock=double.tryParse('${p['stock']}')??0;
    final precio=double.tryParse('${p['sale_price']}')??0;
    showModalBottomSheet(context:context,isScrollControlled:true,showDragHandle:true,
      backgroundColor:const Color(0xFFF3F7FD),
      builder:(modal)=>SafeArea(child:Padding(
      padding:EdgeInsets.only(left:18,right:18,top:8,bottom:MediaQuery.viewInsetsOf(modal).bottom+18),
      child:StatefulBuilder(builder:(ctx,actualizar)=>ConstrainedBox(
        constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(ctx).height*.77),
        child:ListView(shrinkWrap:true,children:[
        SizedBox(height:135,child:_foto(p,alto:135)),const SizedBox(height:10),
        Text(textoLegible(p['name']),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:21)),
        Text('Marca: ${textoLegible(p['brand'])}'),
        Text('Categoría: ${textoLegible(p['categoria'])}'),
        Text(textoLegible(p['description'])),
        const SizedBox(height:8),Text(stock>0?'Existencias: ${stock.toStringAsFixed(0)}':'Agotado'),
        const SizedBox(height:12),
        LayoutBuilder(builder:(ctx,c){
          final controles=Row(mainAxisSize:MainAxisSize.min,children:[
            IconButton(onPressed:cantidad>1?()=>actualizar(()=>cantidad--):null,icon:const Icon(Icons.remove_circle_outline)),
            Text('$cantidad',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            IconButton(onPressed:cantidad<stock?()=>actualizar(()=>cantidad++):null,icon:const Icon(Icons.add_circle_outline)),
          ]);
          final anadir=FilledButton.icon(onPressed:stock<=0?null:(){Navigator.pop(modal);_agregarCarrito(p,cantidad);},
            icon:const Icon(Icons.add_shopping_cart),label:const Text('Añadir a mi lista'));
          if(c.maxWidth<430) {
            return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('Total: \$${(precio*cantidad).toStringAsFixed(2)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
            Center(child:controles),anadir]);
          }
          return Row(children:[controles,const SizedBox(width:8),Expanded(child:anadir)]);
        }),
        Text('Precio unitario: \$${precio.toStringAsFixed(2)}',style:const TextStyle(fontSize:12)),
      ]))))));
  }
  Future<void> _enviarLista(String tipo) async {
    final items=carrito.entries.where((x)=>x.value>0).map((x)=>{'product_id':x.key,'quantity':x.value}).toList();
    if(items.isEmpty)return;
    try{
      await api.solicitar(tipo,items);
      if(!mounted)return;
      setState((){carrito.clear();seleccionados.clear();});
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),content:Text('Solicitud de $tipo enviada. Queda pendiente de aprobación.')));
    }catch(e){
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),content:Text('No se pudo enviar: $e')));
      }
    }
  }
  void _abrirCarrito(){
    showModalBottomSheet(context:context,isScrollControlled:true,showDragHandle:true,builder:(context)=>SafeArea(child:
      Padding(padding:const EdgeInsets.all(18),child:StatefulBuilder(builder:(context,actualizar)=>Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('Mi lista de productos',style:TextStyle(fontWeight:FontWeight.bold,fontSize:21,color:Color(0xFF002254))),
        const Text('Apartados y fiados requieren autorización del vendedor.'),
        const SizedBox(height:10),
        ...carrito.entries.where((x)=>x.value>0).map((x){
          final p=seleccionados[x.key];
          return ListTile(title:Text('${p?['name']??'Producto'}'),subtitle:Text('Cantidad: ${x.value}'),
            trailing:IconButton(onPressed:(){actualizar(()=>carrito.remove(x.key));setState((){});},icon:const Icon(Icons.delete_outline)));
        }),
        if(carrito.isEmpty)const Text('Todavía no has agregado productos.'),
        const SizedBox(height:10),
        FilledButton.icon(onPressed:carrito.isEmpty?null:()=>_enviarLista('Apartado'),icon:const Icon(Icons.inventory),label:const Text('Solicitar apartado')),
        OutlinedButton.icon(onPressed:carrito.isEmpty?null:()=>_enviarLista('Fiado'),icon:const Icon(Icons.receipt_long),label:const Text('Solicitar fiado')),
      ])))));
  }
  void _abrirChat() {
    final ancho=MediaQuery.sizeOf(context).width;
    if(ancho<650){
      showModalBottomSheet(context:context,isScrollControlled:true,showDragHandle:false,
        builder:(ctx)=>SizedBox(height:MediaQuery.sizeOf(ctx).height*.86,child:ChatFlotante(agregarAlCarrito:(p)=>_agregarCarrito(p,1))));
    } else {
      showDialog(context:context,builder:(ctx)=>Dialog(alignment:Alignment.bottomRight,
        insetPadding:const EdgeInsets.fromLTRB(16,24,20,20),
        child:SizedBox(width:450,height:620,child:ChatFlotante(agregarAlCarrito:(p)=>_agregarCarrito(p,1)))));
    }
  }
  Widget _producto(Map<String,dynamic> p){
    return TarjetaCatalogo(producto:p,imagen:_foto(p,alto:130),
      abrirDetalle:()=>_detalle(p),anadir:()=>_detalle(p));
  }
  @override Widget build(BuildContext context){
    return Scaffold(floatingActionButton:FloatingActionButton.extended(onPressed:_abrirChat,icon:const Icon(Icons.smart_toy_outlined),label:const Text('Asistente')),
      appBar:AppBar(toolbarHeight:64,titleSpacing:0,
      title:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1280),
        child:Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[
        if(MediaQuery.sizeOf(context).width>540)...[
          const CircleAvatar(radius:19,backgroundColor:Color(0xFF00C0FF),child:Icon(Icons.storefront_rounded,color:Colors.white,size:23)),
          const SizedBox(width:8),
          const Text('Mi tienda',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)),
          const SizedBox(width:16),
        ],
        Expanded(child:SizedBox(height:44,child:TextField(controller:buscador,
          textInputAction:TextInputAction.search,onSubmitted:(_)=>_cargar(),
          decoration:InputDecoration(hintText:'Buscar productos',prefixIcon:const Icon(Icons.search),
            suffixIcon:IconButton(onPressed:_cargar,icon:const Icon(Icons.arrow_forward)),
            filled:true,fillColor:const Color(0xFFE9F1FA),
            contentPadding:const EdgeInsets.symmetric(vertical:8),
            border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none))))),
        const SizedBox(width:8),
        IconButton(tooltip:'Mi cuenta',onPressed:_abrirCarrito,
          icon:Badge(label:Text('${carrito.values.fold<int>(0,(a,b)=>a+b)}'),child:const Icon(Icons.shopping_cart_outlined))),
        PopupMenuButton<String>(tooltip:'Mi perfil',icon:const Icon(Icons.account_circle_outlined),
          onSelected:(v)async{
            if(v=='apartados'||v=='fiado'||v=='pedidos'){
              Navigator.push(context,MaterialPageRoute(builder:(_)=>const MisMovimientosScreen()));
            } else if(v=='salir'){
              await FirebaseAuth.instance.signOut();
              if(!context.mounted)return;
              Navigator.pushAndRemoveUntil(context,
                MaterialPageRoute(builder:(_)=>const TiendaPublicaScreen()),(_)=>false);
            }
          },itemBuilder:(_)=>const [
            PopupMenuItem(value:'apartados',child:Text('Apartados')),
            PopupMenuItem(value:'fiado',child:Text('Fiado')),
            PopupMenuItem(value:'pedidos',child:Text('Pedidos')),
            PopupMenuDivider(),
            PopupMenuItem(value:'salir',child:Text('Cerrar sesión')),
          ]),
    ]))))),body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1280),child:ListView(padding:const EdgeInsets.all(16),children:[
      const SizedBox(height:12),const Text('Categorías',style:TextStyle(fontWeight:FontWeight.bold,fontSize:19,color:Color(0xFF002254))),
      const SizedBox(height:6),Wrap(spacing:7,runSpacing:5,children:[
        ChoiceChip(label:const Text('Todas'),selected:categoria==null,onSelected:(_){setState(()=>categoria=null);_cargar();}),
        ...categorias.map((c)=>ChoiceChip(label:Text(textoLegible(c['nombre'])),selected:categoria==c['id'],onSelected:(_){setState(()=>categoria=c['id'] as int);_cargar();})),
      ]),
      if(error.isNotEmpty) Padding(padding:const EdgeInsets.all(10),child:Text(error,style:const TextStyle(color:Colors.red))),
      const SizedBox(height:14),
      Row(children:[const Expanded(child:Text('Productos',style:TextStyle(fontWeight:FontWeight.bold,fontSize:19,color:Color(0xFF002254)))),
        if(cargando) const SizedBox(width:20,height:20,child:CircularProgressIndicator(strokeWidth:2)),
        Text('${productos.length} encontrados')]),
      Row(mainAxisAlignment:MainAxisAlignment.end,children:[
        IconButton(tooltip:'Vista lista',onPressed:()=>setState(()=>cuadricula=false),icon:Icon(Icons.view_list,color:!cuadricula?Colors.blue:Colors.grey)),
        IconButton(tooltip:'Vista cuadrícula',onPressed:()=>setState(()=>cuadricula=true),icon:Icon(Icons.grid_view,color:cuadricula?Colors.blue:Colors.grey)),
      ]),
      const SizedBox(height:10),LayoutBuilder(builder:(context,c){
        if(!cuadricula) {
          return Column(children:productos.map((p)=>Card(color:const Color(0xFFE9F1FA),child:ListTile(
          leading:SizedBox(width:60,child:_foto(p,alto:55)),title:Text(textoLegible(p['name'])),
          subtitle:Text('Marca: ${textoLegible(p['brand'])} · ${textoLegible(p['categoria'])} · \$${p['sale_price']}'),
          trailing:const Icon(Icons.add_shopping_cart),onTap:()=>_detalle(p)))).toList());
        }
        final count=((c.maxWidth+10)/270).floor().clamp(1,6).toInt();
        return GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:productos.length,
          gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:count,crossAxisSpacing:8,mainAxisSpacing:8,mainAxisExtent:335),
          itemBuilder:(_,i)=>_producto(productos[i]));
      }),
      if(masVendidos.isNotEmpty)...[
        const SizedBox(height:18),const Text('Más vendidos',style:TextStyle(fontWeight:FontWeight.bold,fontSize:19,color:Color(0xFF002254))),
        const SizedBox(height:8),SizedBox(height:350,child:ListView(scrollDirection:Axis.horizontal,children:masVendidos.map((p)=>SizedBox(width:230,child:_producto(p))).toList())),
      ],
    ])))));
  }
}
