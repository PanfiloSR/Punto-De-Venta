import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/cliente_service.dart';

const _azul = Color(0xFF002254);
const _cielo = Color(0xFF00C0FF);
const _fondo = Color(0xFFE9F1FA);

class SolicitudesScreen extends StatefulWidget {
  const SolicitudesScreen({super.key, this.tipoInicial = 'Fiado'});
  final String tipoInicial;
  @override State<SolicitudesScreen> createState() => _SolicitudesScreenState();
}

class _SolicitudesScreenState extends State<SolicitudesScreen> {
  final api = ClienteService();
  List<Map<String,dynamic>> datos=[];
  bool cargando=true;
  String error='';
  final _busquedaCliente=TextEditingController();
  String _tipoFiltro='Todos';
  @override void dispose(){_busquedaCliente.dispose();super.dispose();}

  @override void initState(){super.initState();_tipoFiltro=widget.tipoInicial;_cargar();}
  Future<void> _cargar() async {
    setState(()=>cargando=true);
    try {final r=await api.solicitudesPersonal(buscar:_busquedaCliente.text,tipo:_tipoFiltro);if(mounted)setState((){datos=r;error='';});}
    catch(e){if(mounted)setState(()=>error='$e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  void _mensaje(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s),duration: const Duration(seconds: 3),));}
  Future<void> _accion(Map<String,dynamic> solicitud,String accion) async {
    final titulo=accion=='autorizar'?'Preparar y reservar productos':accion=='cancelar'?'Cancelar la reserva':'Rechazar solicitud';
    final detalle=accion=='autorizar'?'Se reservarán las unidades, pero todavía no se descontará el stock físico ni se registrará una venta.':
      accion=='cancelar'?'Las unidades reservadas volverán a estar disponibles.':'La solicitud se marcará como rechazada.';
    final confirmar=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(titulo),content:Text(detalle),actions:[
      TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Volver')),
      FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))]));
    if(confirmar!=true)return;
    try {await api.accionSolicitud('${solicitud['_id']}',accion);await _cargar();_mensaje('Solicitud actualizada.');}
    catch(e){_mensaje('Error: $e');}
  }

  Future<void> _registrarVenta(Map<String,dynamic> solicitud) async {
    final fiado='${solicitud['tipo']}'=='Fiado';
    final total=double.tryParse('${solicitud['total']}')??0;
    if(solicitud['pagado_en_linea']==true&&!fiado){
      final confirmar=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Apartado pagado en línea'),
        content:Text('${solicitud['client_name']} ya pagó \$${total.toStringAsFixed(2)} con tarjeta (Stripe). '
          'No cobres de nuevo: confirma solo la entrega de los productos.'),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar entrega')),
        ],
      ));
      if(confirmar!=true)return;
      try{
        await api.registrarEntrega('${solicitud['_id']}',metodo:'Tarjeta');
        await _cargar();
        _mensaje('Entrega registrada. El apartado ya estaba pagado en línea.');
      }catch(e){_mensaje('$e');}
      return;
    }
    final efectivo=TextEditingController(text:total.toStringAsFixed(2));
    String metodo='Efectivo';
    final items=(solicitud['items'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
    double recibido=total;
    final confirmado=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,actualizar){
      recibido=double.tryParse(efectivo.text.replaceAll(',','.'))??0;
      final cambio=metodo=='Efectivo'?recibido-total:0.0;
      return AlertDialog(
        title:Text(fiado?'Registrar entrega a fiado':'Registrar venta del apartado'),
        content:SizedBox(width:520,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('Cliente: ${solicitud['client_name']}',style:const TextStyle(fontWeight:FontWeight.w600)),
          const SizedBox(height:12),
          ...items.map((p)=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[
            Expanded(child:Text('${p['name']} × ${p['quantity']}')),
            Text('\$${(double.tryParse('${p['subtotal']}')??0).toStringAsFixed(2)}')]))),
          const Divider(),Text('Total: \$${total.toStringAsFixed(2)}',style:const TextStyle(fontSize:23,color:_azul,fontWeight:FontWeight.w800)),
          const SizedBox(height:12),
          if(fiado)...[
            const Text('Esta entrega se registra como una venta a FIADO con cobro pendiente. El cliente podrá liquidar después.'),
          ] else ...[
            DropdownButtonFormField<String>(initialValue:metodo,isExpanded:true,
              decoration:const InputDecoration(labelText:'Método de cobro',border:OutlineInputBorder()),
              items:['Efectivo','Tarjeta','Transferencia'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),
              onChanged:(v){if(v!=null)actualizar(()=>metodo=v);}),
            const SizedBox(height:12),
            TextField(controller:efectivo,keyboardType:const TextInputType.numberWithOptions(decimal:true),
              inputFormatters:[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              onChanged:(_)=>actualizar((){}),
              decoration:InputDecoration(border:const OutlineInputBorder(),labelText:metodo=='Efectivo'?'Efectivo recibido':'Importe pagado')),
            const SizedBox(height:10),
            Text('Cambio: \$${(cambio>0?cambio:0).toStringAsFixed(2)}',style:const TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
            if(recibido<total)const Text('El importe recibido es insuficiente.',style:TextStyle(color:Colors.red)),
          ],
          const SizedBox(height:10),
          const Text('Solo al confirmar se registrará la venta y se descontará el inventario una vez.',style:TextStyle(fontSize:12)),
        ]))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton.icon(onPressed:(!fiado&&recibido<total)?null:()=>Navigator.pop(ctx,true),
          icon:const Icon(Icons.receipt_long_outlined),label:Text(fiado?'Registrar fiado':'Cobrar y registrar venta'))],
      );
    }));
    if(confirmado!=true){efectivo.dispose();return;}
    final importe=double.tryParse(efectivo.text.replaceAll(',','.'))??0;
    // El controlador se libera tras cerrar el diálogo; no se accede desde el modal.
    try {
      final r=await api.registrarEntrega('${solicitud['_id']}',metodo:metodo,montoRecibido:fiado?null:importe);
      await _cargar();
      if(!mounted)return;
      final v=(r['venta'] is Map)?Map<String,dynamic>.from(r['venta']):<String,dynamic>{};
      final cambio=double.tryParse('${r['cambio']??0}')??0;
      if(fiado){_mensaje('Fiado entregado. Se emitirá ticket cuando se liquide.');return;}
      await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
        title:const Row(children:[Icon(Icons.check_circle,color:Colors.green),SizedBox(width:8),Text('Ticket de venta')]),
        content:SizedBox(width:420,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Folio: ${v['_id']??''}',style:const TextStyle(fontSize:12)),
          Text('Cliente: ${solicitud['client_name']}'),
          Text('Origen: ${solicitud['tipo']}'),
          Text('Estado: ${fiado?'Pago pendiente':'Pagado'}'),
          const Divider(),
          ...items.map((p)=>Text('${p['name']} × ${p['quantity']} — \$${p['subtotal']}')),
          const Divider(),Text('TOTAL: \$${total.toStringAsFixed(2)}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:19)),
          if(!fiado)...[Text('Recibido: \$${importe.toStringAsFixed(2)}'),Text('Cambio: \$${cambio.toStringAsFixed(2)}')],
        ]))),actions:[
          TextButton.icon(onPressed:()async {
            final sb=StringBuffer('TICKET DE VENTA\n');
            sb.writeln('Folio: ${v['_id']??''}');sb.writeln('Cliente: ${solicitud['client_name']}');
            sb.writeln('Tipo: ${solicitud['tipo']}');
            for(final item in items){sb.writeln('${item['name']} × ${item['quantity']} = \$${item['subtotal']}');}
            sb.writeln('TOTAL: \$${total.toStringAsFixed(2)}');
            sb.writeln(fiado?'COBRO PENDIENTE':'Recibido: \$${importe.toStringAsFixed(2)} | Cambio: \$${cambio.toStringAsFixed(2)}');
            await Clipboard.setData(ClipboardData(text:sb.toString()));
            if(ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
      duration: Duration(seconds: 3),content:Text('Ticket copiado.')));
            }
          },icon:const Icon(Icons.copy),label:const Text('Copiar ticket')),
          FilledButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cerrar'))]));
    }catch(e){_mensaje('No se registró la venta: $e');}
    finally{efectivo.dispose();}
  }

  Future<void> _liquidar(Map<String,dynamic> solicitud) async {
    final total=double.tryParse('${solicitud['total']}')??0;
    final monto=TextEditingController(text:total.toStringAsFixed(2));
    String metodo='Efectivo';
    final confirmar=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,actualizar)=>AlertDialog(
      title:Text('Liquidar ${solicitud['tipo']}'),
      content:SizedBox(width:400,child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('Saldo: \$${total.toStringAsFixed(2)}'),const SizedBox(height:12),
        DropdownButtonFormField<String>(initialValue:metodo,items:['Efectivo','Tarjeta','Transferencia'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v){if(v!=null)actualizar(()=>metodo=v);}),
        const SizedBox(height:10),TextField(controller:monto,keyboardType:TextInputType.number,onChanged:(_)=>actualizar((){}),decoration:const InputDecoration(labelText:'Monto recibido',border:OutlineInputBorder())),
        Text('Cambio: \$${((double.tryParse(monto.text)??0)-total).clamp(0,double.infinity).toStringAsFixed(2)}')
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:(double.tryParse(monto.text)??0)<total?null:()=>Navigator.pop(ctx,true),child:const Text('Registrar pago'))])));
    if(confirmar!=true){monto.dispose();return;}
    try{await api.liquidarSolicitud('${solicitud['_id']}',metodo:metodo,montoRecibido:double.tryParse(monto.text)??0);await _cargar();
      if(mounted){
        final lineas=(solicitud['items'] as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
        final recibido=double.tryParse(monto.text)??total;
        final cambio=metodo=='Efectivo'?recibido-total:0.0;
        final ticket=StringBuffer('TICKET - VENTA LIQUIDADA\n')
          ..writeln('Cliente: ${solicitud['client_name']}')
          ..writeln('Origen: ${solicitud['tipo']}')
          ..writeln('Estado: Pagado');
        for(final x in lineas){ticket.writeln('${x['name']} x ${x['quantity']} = \$${x['subtotal']}');}
        ticket.writeln('TOTAL: \$${total.toStringAsFixed(2)}');
        ticket.writeln('Recibido: \$${recibido.toStringAsFixed(2)}');
        ticket.writeln('Cambio: \$${cambio.toStringAsFixed(2)}');
        await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Ticket de venta pagada'),
          content:SizedBox(width:420,child:SingleChildScrollView(child:Text(ticket.toString(),style:const TextStyle(fontFamily:'monospace')))),
          actions:[TextButton.icon(onPressed:()async {await Clipboard.setData(ClipboardData(text:ticket.toString()));},
            icon:const Icon(Icons.copy),label:const Text('Copiar ticket')),
            FilledButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cerrar')),
          ]));
      }
      _mensaje('${solicitud['tipo']} liquidado.');}
    catch(e){_mensaje('No se pudo liquidar: $e');}finally{monto.dispose();}
  }

  Future<void> _nuevaSolicitud() async {
    try{
      final clientes=await api.clientesPersonal();
      final productos=await api.catalogoPublico();
      if(!mounted)return;
      if(productos.isEmpty){_mensaje('No hay productos disponibles.');return;}
      String tipo=widget.tipoInicial;
      String identificacion='nombre';
      String email='';
      String nombre='';
      final buscar=TextEditingController();
      final seleccion=<String,double>{};
      final index={for(final p in productos)'${p['id']}':p};
      final enviar=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,actualizar){
        final filtrados=productos.where((p){final q=buscar.text.toLowerCase().trim();return q.isEmpty||['name','brand','categoria'].any((k)=>'${p[k]??''}'.toLowerCase().contains(q));}).toList();
        return AlertDialog(title:const Text('Nuevo apartado o fiado'),content:SizedBox(width:620,height:MediaQuery.sizeOf(ctx).height*.65,child:Column(children:[
          Wrap(spacing:12,runSpacing:8,children:[
            DropdownButton<String>(value:tipo,items:['Apartado','Fiado'].map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),onChanged:(v){if(v!=null)actualizar(()=>tipo=v);}),
            DropdownButton<String>(value:identificacion,items:const [DropdownMenuItem(value:'nombre',child:Text('Cliente por nombre')),DropdownMenuItem(value:'cuenta',child:Text('Cuenta registrada'))],onChanged:(v){if(v!=null)actualizar(()=>identificacion=v);}),
          ]),
          if(identificacion=='cuenta')DropdownButtonFormField<String>(key:const ValueKey('cuenta'),isExpanded:true,initialValue:email.isEmpty?null:email,
            decoration:const InputDecoration(labelText:'Cuenta del Cliente'),items:clientes.map((x)=>DropdownMenuItem(value:'${x['email']}',child:Text('${x['name']} · ${x['email']}',overflow:TextOverflow.ellipsis))).toList(),onChanged:(v){if(v!=null)actualizar(()=>email=v);})
          else TextField(key:const ValueKey('nombre'),onChanged:(v)=>nombre=v,decoration:const InputDecoration(labelText:'Nombre del cliente')),
          const SizedBox(height:10),TextField(controller:buscar,onChanged:(_)=>actualizar((){}),decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'Buscar producto por nombre o marca',suffixIcon:IconButton(onPressed:(){buscar.clear();actualizar((){});},icon:const Icon(Icons.close)),border:const OutlineInputBorder())),
          const SizedBox(height:6),Expanded(child:ListView.builder(itemCount:filtrados.length,itemBuilder:(_,i){
            final p=filtrados[i],id='${p['id']}';final stock=double.tryParse('${p['stock']}')??0;
            final cantidad=seleccion[id]??0;
            return Card(color:_fondo,child:ListTile(dense:true,title:Text('${p['name']}'),subtitle:Text('\$${p['sale_price']} · Disponibles: $stock'),
              trailing:SizedBox(width:140,child:Row(children:[
                IconButton(onPressed:cantidad>0?()=>actualizar(()=>seleccion[id]=cantidad-1):null,icon:const Icon(Icons.remove_circle_outline)),
                Expanded(child:Text('${cantidad.toInt()}',textAlign:TextAlign.center)),
                IconButton(onPressed:cantidad<stock?()=>actualizar(()=>seleccion[id]=cantidad+1):null,icon:const Icon(Icons.add_circle_outline)),
              ]))));
          })),
          const SizedBox(height:6),Text('Productos en la lista: ${seleccion.values.where((q)=>q>0).length}',style:const TextStyle(fontWeight:FontWeight.bold)),
          if(seleccion.values.any((q)=>q>0))SizedBox(height:75,child:ListView(children:seleccion.entries.where((x)=>x.value>0).map((x)=>Text('${index[x.key]?['name']} × ${x.value.toInt()}')).toList())),
        ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:seleccion.values.every((v)=>v<=0)?null:()=>Navigator.pop(ctx,true),child:const Text('Enviar solicitud'))]);
      }));
      if(enviar==true){
        if(identificacion=='nombre'&&nombre.trim().length<2){_mensaje('Escribe el nombre del cliente.');return;}
        if(identificacion=='cuenta'&&email.isEmpty){_mensaje('Selecciona una cuenta de cliente.');return;}
        final items=seleccion.entries.where((x)=>x.value>0).map((x)=>{'product_id':x.key,'quantity':x.value}).toList();
        await api.crearSolicitudPersonalItems(email:identificacion=='cuenta'?email:'',nombre:identificacion=='nombre'?nombre.trim():'',tipo:tipo,items:items);
        await _cargar();_mensaje('Solicitud creada. Ahora puede prepararse.');
      }
      buscar.dispose();
    }catch(e){_mensaje('No se pudo crear el apartado: $e');}
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Solicitudes y apartados'),actions:[IconButton(onPressed:_cargar,icon:const Icon(Icons.refresh))]),
    floatingActionButton:FloatingActionButton.extended(onPressed:_nuevaSolicitud,backgroundColor:_cielo,icon:const Icon(Icons.add),label:const Text('Nuevo apartado / fiado')),
    body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1000),child:cargando?const Center(child:CircularProgressIndicator()):RefreshIndicator(onRefresh:_cargar,child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,110),children:[
      TextField(controller:_busquedaCliente,onChanged:(_)=>setState((){}),onSubmitted:(_)=>_cargar(),textInputAction:TextInputAction.search,
        decoration:InputDecoration(hintText:'Buscar por nombre o correo (historial de apartados y fiados)',
          prefixIcon:IconButton(icon:const Icon(Icons.search),onPressed:_cargar),suffixIcon:IconButton(icon:const Icon(Icons.close),onPressed:(){_busquedaCliente.clear();setState((){});_cargar();}),
          filled:true,fillColor:_fondo,border:const OutlineInputBorder())),
      const SizedBox(height:10),
      Wrap(spacing:8,children:['Todos','Apartado','Fiado'].map((t)=>ChoiceChip(
        label:Text(t=='Todos'?'Todos':t=='Apartado'?'Apartados':'Fiados'),
        selected:_tipoFiltro==t,onSelected:(_){setState(()=>_tipoFiltro=t);_cargar();})).toList()),
      const SizedBox(height:12),
      if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
      if(datos.isEmpty)const Padding(padding:EdgeInsets.all(32),child:Text('Aún no hay solicitudes.')),
      ...datos.where((s){
        final q=_busquedaCliente.text.trim().toLowerCase();
        final coincide=_tipoFiltro=='Todos'||'${s['tipo']}'==_tipoFiltro;
        return coincide&&(q.isEmpty||'${s['client_name']} ${s['client_email']}'.toLowerCase().contains(q));
      }).map((s){
        final estado='${s['estatus']}',items=(s['items'] as List? ?? []);
        final total=double.tryParse('${s['total']}')??0;
        return Card(color:_fondo,margin:const EdgeInsets.only(bottom:12),child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Wrap(spacing:14,children:[Text('${s['tipo']} · $estado',style:const TextStyle(color:_azul,fontSize:19,fontWeight:FontWeight.bold)),Text('\$${total.toStringAsFixed(2)}',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            if(s['pagado_en_linea']==true)const Text('Pagado en línea ✓',style:TextStyle(color:Colors.green,fontWeight:FontWeight.bold))]),const SizedBox(height:4),Text('${s['client_name']} · ${s['client_email']??''}'),
          if(s['_legacy']==true)const Padding(padding:EdgeInsets.only(top:5),child:Text('Registro anterior: ya fue entregado y descontado. Solo falta cobrar.',style:TextStyle(fontSize:12,color:Colors.deepOrange))),
          const Divider(),...items.map((p)=>Padding(padding:const EdgeInsets.symmetric(vertical:3),child:Text('${p['name']} × ${p['quantity']}'))),
          const SizedBox(height:10),Wrap(spacing:8,runSpacing:7,children:[
            if(estado=='Pendiente')...[
              FilledButton.icon(onPressed:()=>_accion(s,'autorizar'),icon:const Icon(Icons.inventory_2_outlined),label:const Text('Preparar / Reservar')),
              OutlinedButton(onPressed:()=>_accion(s,'rechazar'),child:const Text('Rechazar'))],
            if(estado=='Preparado')...[
              FilledButton.icon(onPressed:()=>_registrarVenta(s),icon:const Icon(Icons.point_of_sale),label:const Text('Registrar venta')),
              OutlinedButton.icon(onPressed:()=>_accion(s,'cancelar'),icon:const Icon(Icons.close),label:const Text('Cancelar reserva'))],
            if(estado=='Entregado')FilledButton.icon(onPressed:()=>_liquidar(s),icon:const Icon(Icons.payments),label:Text('Cobrar ${s['tipo']}')),
          ])
        ])));
      }),
    ])))));
}
