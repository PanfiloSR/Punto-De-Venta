import 'dart:convert';
import 'package:flutter/material.dart';
import '../services/cliente_service.dart';
import 'login_screen.dart';
import '../utils/texto_legible.dart';
import '../widgets/tarjeta_catalogo.dart';

class TiendaPublicaScreen extends StatefulWidget {
  const TiendaPublicaScreen({super.key});
  @override State<TiendaPublicaScreen> createState()=>_TiendaPublicaScreenState();
}
class _TiendaPublicaScreenState extends State<TiendaPublicaScreen> {
  final api=ClienteService();
  final buscar=TextEditingController();
  List<Map<String,dynamic>> productos=[],destacados=[],categorias=[];
  int? categoria;
  bool cargando=true,cuadricula=true;
  String error='';
  @override void initState(){super.initState();_iniciar();}
  Future<void> _iniciar() async {
    try{
      final cs=await api.categoriasPublicas();
      final ds=await api.destacados();
      if(mounted)setState((){categorias=cs;destacados=ds;});
      await _cargar();
    }catch(e){if(mounted)setState((){error='No se pudo cargar la tienda: $e';cargando=false;});}
  }
  Future<void> _cargar() async {
    setState(()=>cargando=true);
    try{final ps=await api.catalogoPublico(categoria:categoria,buscar:buscar.text);
      if(mounted)setState((){productos=ps;error='';});}
    catch(e){if(mounted)setState(()=>error='Error al consultar catálogo: $e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  @override void dispose(){buscar.dispose();super.dispose();}
  Widget foto(Map<String,dynamic> p){
    final v='${p['image']??''}';
    final falla=Container(height:145,color:Colors.white,child:const Center(child:Icon(Icons.shopping_basket_outlined,size:64,color:Color(0xFF00C0FF))));
    if(v.startsWith('https://'))return Image.network(v,height:145,width:double.infinity,fit:BoxFit.contain,errorBuilder:(_,__,___)=>falla);
    if(v.startsWith('data:image/')){
      try{return Image.memory(base64Decode(v.substring(v.indexOf(',')+1)),height:145,width:double.infinity,fit:BoxFit.contain,errorBuilder:(_,__,___)=>falla);}catch(_){return falla;}
    }
    return falla;
  }
  void detalles(Map<String,dynamic> p){
    final nombre = textoLegible(p['name']);
    final marca = textoLegible(p['brand'] ?? p['marca']);
    final categoria = textoLegible(p['categoria']);
    final descripcion = textoLegible(p['description']);
    final precio = double.tryParse('${p['sale_price']}') ?? 0;
    final stock = double.tryParse('${p['stock']}') ?? 0;
    int cantidad = 1;
    showModalBottomSheet(context:context, isScrollControlled:true, showDragHandle:true,
      backgroundColor: const Color(0xFFF3F7FD),
      builder:(modal)=>SafeArea(child:Padding(
        padding:EdgeInsets.only(left:18,right:18,top:8,bottom:MediaQuery.viewInsetsOf(modal).bottom+18),
        child:StatefulBuilder(builder:(ctx,actualizar)=>ConstrainedBox(
          constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(ctx).height*.77),
          child:ListView(shrinkWrap:true,children:[
            SizedBox(height:145,child:foto(p)),const SizedBox(height:12),
            Text(nombre,style:const TextStyle(fontSize:21,fontWeight:FontWeight.w800,color:Color(0xFF002254))),
            Text('Marca: ${marca.isEmpty ? 'Sin marca' : marca}'),
            Text('Categoría: ${categoria.isEmpty ? 'Sin categoría' : categoria}'),
            const SizedBox(height:8),Text(descripcion),
            const SizedBox(height:10),Text(stock>0?'Existencias: ${stock.toStringAsFixed(0)}':'Agotado'),
            const SizedBox(height:12),
            LayoutBuilder(builder:(ctx,c){
              final contador=Row(mainAxisSize:MainAxisSize.min,children:[
                IconButton(onPressed:cantidad>1?()=>actualizar(()=>cantidad--):null,icon:const Icon(Icons.remove_circle_outline)),
                Text('$cantidad',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
                IconButton(onPressed:stock<=0||cantidad>=stock?null:()=>actualizar(()=>cantidad++),icon:const Icon(Icons.add_circle_outline)),
              ]);
              final boton=FilledButton.icon(onPressed:stock<=0?null:(){Navigator.pop(modal);Navigator.push(context,MaterialPageRoute(builder:(_)=>const LoginScreen()));},
                icon:const Icon(Icons.add_shopping_cart),label:const Text('Iniciar sesión para añadir'));
              if(c.maxWidth<430) {
                return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Text('Total: \$${(precio*cantidad).toStringAsFixed(2)}',style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
                Center(child:contador),boton]);
              }
              return Row(children:[contador,const SizedBox(width:8),Expanded(child:boton)]);
            }),
            Text('Precio unitario: \$${precio.toStringAsFixed(2)}',style:const TextStyle(fontSize:12)),
          ]))))));
  }
  Widget tarjeta(Map<String,dynamic> p,double ancho){
    return SizedBox(width:ancho,height:335,child:TarjetaCatalogo(
      producto:p, imagen:foto(p), abrirDetalle:()=>detalles(p),
      anadir:()=>detalles(p),
    ));
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(toolbarHeight:64,titleSpacing:0,
      title:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1280),
        child:Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[
        if(MediaQuery.sizeOf(context).width>540)...[
          const CircleAvatar(radius:19,backgroundColor:Color(0xFF00C0FF),child:Icon(Icons.storefront_rounded,color:Colors.white,size:23)),
          const SizedBox(width:8),
          const Text('Mi tienda',style:TextStyle(fontSize:17,fontWeight:FontWeight.w800)),
          const SizedBox(width:16),
        ],
        Expanded(child:SizedBox(height:44,child:TextField(controller:buscar,
          onSubmitted:(_)=>_cargar(),textInputAction:TextInputAction.search,
          decoration:InputDecoration(hintText:'Buscar productos',prefixIcon:const Icon(Icons.search),
            suffixIcon:IconButton(onPressed:_cargar,icon:const Icon(Icons.arrow_forward)),
            filled:true,fillColor:const Color(0xFFE9F1FA),
            contentPadding:const EdgeInsets.symmetric(vertical:8),
            border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none))))),
        const SizedBox(width:8),
        IconButton(tooltip:'Iniciar sesión',onPressed:()=>Navigator.push(context,
          MaterialPageRoute(builder:(_)=>const LoginScreen())),
          icon:const Icon(Icons.account_circle_outlined)),
      ]))))),
    body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1280),child:ListView(padding:const EdgeInsets.all(16),children:[
      const SizedBox(height:16),const Text('Categorías',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:Color(0xFF002254))),
      const SizedBox(height:8),Wrap(spacing:7,runSpacing:4,children:[
        ChoiceChip(label:const Text('Todas'),selected:categoria==null,onSelected:(_){setState(()=>categoria=null);_cargar();}),
        ...categorias.map((x)=>ChoiceChip(label:Text(textoLegible(x['nombre'])),selected:categoria==x['id'],onSelected:(_){setState(()=>categoria=x['id'] as int);_cargar();})),
      ]),
      const SizedBox(height:18),Row(children:[const Expanded(child:Text('Productos',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:Color(0xFF002254)))),IconButton(tooltip:'Vista lista',onPressed:()=>setState(()=>cuadricula=false),icon:Icon(Icons.view_list,color:!cuadricula?Colors.blue:Colors.grey)),IconButton(tooltip:'Vista cuadrícula',onPressed:()=>setState(()=>cuadricula=true),icon:Icon(Icons.grid_view,color:cuadricula?Colors.blue:Colors.grey))]),
      if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
      if(cargando)const Center(child:CircularProgressIndicator()),
      if(!cargando&&productos.isEmpty)const Text('No se encontraron productos.'),
      if(!cargando)LayoutBuilder(builder:(context,c){
        if(!cuadricula){
          return Column(children:productos.map((p)=>Card(color:const Color(0xFFE9F1FA),child:ListTile(
            leading:SizedBox(width:70,height:70,child:foto(p)),title:Text(textoLegible(p['name'])),
            subtitle:Text('Marca: ${textoLegible(p['brand'])} · ${textoLegible(p['categoria'])} · \$${p['sale_price']}'),onTap:()=>detalles(p)))).toList());
        }
        const anchoMax=270.0;
        final cols=((c.maxWidth+10)/(anchoMax+10)).floor().clamp(1,6).toInt();
        final w=(c.maxWidth-(cols-1)*10)/cols;
        return Wrap(spacing:10,runSpacing:10,children:productos.map((p)=>tarjeta(p,w)).toList());
      }),
      const SizedBox(height:26),
      if(destacados.isNotEmpty)...[
        const SizedBox(height:18),const Text('Más vendidos',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:Color(0xFF002254))),
        const SizedBox(height:8),SizedBox(height:350,child:ListView(scrollDirection:Axis.horizontal,children:destacados.map((p)=>tarjeta(p,245)).toList())),
      ],
    ]))),
  );
}
