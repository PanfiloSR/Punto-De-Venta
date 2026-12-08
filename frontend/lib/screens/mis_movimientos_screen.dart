import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../services/cliente_service.dart';

class MisMovimientosScreen extends StatefulWidget {
  const MisMovimientosScreen({super.key});
  @override State<MisMovimientosScreen> createState()=>_MisMovimientosScreenState();
}
class _MisMovimientosScreenState extends State<MisMovimientosScreen> {
  final api=ClienteService();
  List<Map<String,dynamic>> solicitudes=[],compras=[];
  bool cargando=true;String error='';
  String pagando=''; // id del apartado que se está pagando en este momento
  @override void initState(){super.initState();_cargar();}
  Future<void> _cargar() async {
    try{
      final ss=await api.misSolicitudes();final cc=await api.misCompras();
      if(mounted)setState((){solicitudes=ss;compras=cc;error='';});
    }catch(e){if(mounted)setState(()=>error='$e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }

  void _aviso(String texto){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(texto)));
  }

  // 1) Pide a nuestro backend la sesión de pago, 2) muestra el formulario de Stripe en un diálogo,
  // 3) espera la confirmación, 4) recarga la lista.
  Future<void> _pagar(Map<String,dynamic> x) async {
    final id='${x['_pg_id']}';
    setState(()=>pagando=id);
    try{
      final r=await api.crearPagoApartado(id);
      if(r['estado']=='pagado'){await _cargar();_aviso('Este apartado ya estaba pagado.');return;}
      final secreto=r['client_secret']?.toString();
      final sid=r['session_id']?.toString();
      if(secreto==null||sid==null)throw Exception('No se recibió el formulario de pago.');
      if(!mounted)return;
      final pagado=await _mostrarPago(secreto,sid,'${x['total']}');
      await _cargar();
      _aviso(pagado?'Pago recibido. Tu apartado quedó pagado.':'No se confirmó el pago. Si ya pagaste, toca actualizar en unos segundos.');
    }catch(e){
      _aviso(e.toString().replaceFirst('Exception: ',''));
    }finally{
      if(mounted)setState(()=>pagando='');
    }
  }

  // Diálogo que oscurece el fondo y muestra el formulario de Stripe. Consulta el estado
  // cada 3 s (máximo 10 min) y se cierra solo cuando el pago se confirma.
  Future<bool> _mostrarPago(String secreto,String sid,String total) async {
    final controlador=WebViewController();
    if(!kIsWeb)await controlador.setJavaScriptMode(JavaScriptMode.unrestricted); // en web no se admite
    await controlador.loadRequest(Uri.parse(api.urlPagoEmbebido(secreto)));
    if(!mounted)return false;
    bool cerrado=false;
    final dialogo=showDialog<void>(
      context:context,barrierDismissible:false,
      builder:(ctx)=>Dialog(
        insetPadding:const EdgeInsets.all(16),
        child:ConstrainedBox(
          constraints:const BoxConstraints(maxWidth:520,maxHeight:760),
          child:Column(children:[
            Padding(padding:const EdgeInsets.fromLTRB(20,8,8,0),child:Row(children:[
              Expanded(child:Text('Pagar apartado · \$$total',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold))),
              IconButton(tooltip:'Cerrar',onPressed:(){cerrado=true;Navigator.of(ctx).pop();},icon:const Icon(Icons.close)),
            ])),
            const Divider(height:1),
            Expanded(child:WebViewWidget(controller:controlador)),
          ]),
        ),
      ),
    );
    var pagado=false;
    for(var i=0;i<200&&!cerrado&&mounted;i++){
      await Future.delayed(const Duration(seconds:3));
      if(cerrado||!mounted)break;
      try{
        final estado=await api.estadoPago(sid);
        if(estado=='pagado'){pagado=true;break;}
        if(estado=='expirado')break;
      }catch(_){/* se reintenta en la siguiente vuelta */}
    }
    if(pagado)await Future.delayed(const Duration(seconds:2)); // deja ver "Pago recibido"
    if(!cerrado&&mounted)Navigator.of(context,rootNavigator:true).pop();
    await dialogo;
    return pagado;
  }

  // Precio y, a su lado, el botón "Pagar" (o la marca de pagado).
  Widget _precioYPago(Map<String,dynamic> x){
    final precio=Text('\$${x['total']}');
    final pagado=x['pagado_en_linea']==true;
    final id=x['_pg_id']?.toString();
    final preparado=x['tipo']=='Apartado'&&x['estatus']=='Preparado';
    if(pagado&&preparado){
      return Row(mainAxisSize:MainAxisSize.min,children:[
        precio,const SizedBox(width:10),
        const Icon(Icons.check_circle,color:Colors.green,size:18),const SizedBox(width:4),
        const Text('Pagado en línea',style:TextStyle(color:Colors.green,fontWeight:FontWeight.bold)),
      ]);
    }
    if(preparado&&id!=null){
      return Row(mainAxisSize:MainAxisSize.min,children:[
        precio,const SizedBox(width:10),
        FilledButton.icon(
          onPressed:pagando.isNotEmpty?null:()=>_pagar(x),
          icon:pagando==id
            ?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white))
            :const Icon(Icons.credit_card,size:18),
          label:const Text('Pagar'),
        ),
      ]);
    }
    return precio;
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Mi cuenta'),actions:[IconButton(onPressed:_cargar,icon:const Icon(Icons.refresh))]),
    body:cargando?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
      ListTile(leading:const CircleAvatar(child:Icon(Icons.person)),title:Text(FirebaseAuth.instance.currentUser?.email??'Cliente'),subtitle:const Text('Perfil del cliente')),
      if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
      const SizedBox(height:18),const Text('Mis solicitudes de apartado y fiado',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Color(0xFF002254))),
      if(solicitudes.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('No has enviado solicitudes.')),
      ...solicitudes.map((x)=>Card(child:ListTile(title:Text('${x['tipo']} · ${x['estatus']}'),
        subtitle:Text([
          (x['items'] as List? ?? []).map((i)=>'${i['name']} × ${i['quantity']}').join(', '),
          if(x['tipo']=='Apartado'&&x['estatus']=='Pendiente')'Podrás pagarlo en línea cuando la tienda lo prepare.',
        ].join('\n')),
        trailing:_precioYPago(x)))),
      const SizedBox(height:18),const Text('Mis compras y ventas pendientes',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold,color:Color(0xFF002254))),
      if(compras.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('Aún no tienes compras registradas con tu cuenta.')),
      ...compras.map((x)=>Card(child:ListTile(title:Text('Venta · ${x['estatus']}'),
        subtitle:Text((x['items'] as List? ?? []).map((i)=>'${i['name']} × ${i['quantity']}').join(', ')),
        trailing:Text('\$${x['total']}')))),
    ]),
  );
}