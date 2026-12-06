import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ReportesScreen extends StatefulWidget {
  const ReportesScreen({super.key});
  @override State<ReportesScreen> createState()=>_ReportesScreenState();
}
class _ReportesScreenState extends State<ReportesScreen> {
  static const azul=Color(0xFF002254);
  static const claro=Color(0xFFE9F1FA);
  static const cielo=Color(0xFF00C0FF);
  final Dio dio=Dio();
  DateTime dia=DateTime.now();
  String periodo='dia';
  bool cargando=false;
  Map<String,dynamic>? datos;
  String? error;
  static String get _base {
    const definida=String.fromEnvironment('API_BASE_URL');
    if(definida.isNotEmpty)return definida.replaceAll(RegExp(r'/+$'),'');
    return kIsWeb?'http://localhost:3000':'https://puntodeventabackend.onrender.com';
  }
  String get _fecha=>'${dia.year.toString().padLeft(4,'0')}-${dia.month.toString().padLeft(2,'0')}-${dia.day.toString().padLeft(2,'0')}';
  Future<Options> _autorizacion({bool bytes=false}) async {
    final token=await FirebaseAuth.instance.currentUser?.getIdToken();
    if(token==null)throw Exception('Inicia sesión para consultar reportes.');
    return Options(headers:{'Authorization':'Bearer $token'},responseType:bytes?ResponseType.bytes:ResponseType.json);
  }
  @override void initState(){super.initState();_cargar();}
  Future<void> _cargar() async {
    if(mounted)setState((){cargando=true;error=null;});
    try {
      final r=await dio.get('$_base/api/reportes',queryParameters:{'periodo':periodo,'fecha':_fecha},options:await _autorizacion());
      if(mounted)setState(()=>datos=Map<String,dynamic>.from(r.data as Map));
    }catch(e){if(mounted)setState(()=>error='$e');}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  Future<void> _excel() async {
    try {
      final r=await dio.get<List<int>>('$_base/api/reportes/excel',
        queryParameters:{'periodo':periodo,'fecha':_fecha},options:await _autorizacion(bytes:true));
      final bytes=Uint8List.fromList(r.data??[]);
      if(bytes.isEmpty)throw Exception('El archivo está vacío.');
      final nombre='ventas_${periodo}_$_fecha.xlsx';
      await FilePicker.platform.saveFile(dialogTitle:'Guardar reporte de ventas',
        fileName:nombre,type:FileType.custom,allowedExtensions:['xlsx'],bytes:bytes);
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      duration: Duration(seconds: 3),content:Text('Excel generado; verifica la carpeta de descargas.')));
      }
    }catch(e){if(mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 3),content:Text('No se pudo descargar Excel: $e')));
    }}
  }
  Widget _monto(String titulo,dynamic valor)=>Container(
    padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:claro,borderRadius:BorderRadius.circular(14)),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(titulo,style:const TextStyle(fontSize:12,color:azul)),const SizedBox(height:6),
      Text('\$${(num.tryParse('$valor')??0).toStringAsFixed(2)}',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:azul))]));
  @override Widget build(BuildContext context){
    final resumen=datos!=null && datos!['resumen'] is Map
        ? Map<String,dynamic>.from(datos!['resumen'] as Map) : <String,dynamic>{};
    final ventas=(datos == null ? <dynamic>[] : (datos!['registros'] as List? ?? <dynamic>[]))
        .whereType<Map>().toList();
    return Scaffold(appBar:AppBar(title:const Text('Reportes de ventas')),
      body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1050),
        child:ListView(padding:const EdgeInsets.all(18),children:[
          Wrap(spacing:10,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
            SegmentedButton<String>(segments:const [ButtonSegment(value:'dia',label:Text('Día')),
              ButtonSegment(value:'semana',label:Text('Semana')),ButtonSegment(value:'mes',label:Text('Mes'))],
              selected:{periodo},onSelectionChanged:(v){setState(()=>periodo=v.first);_cargar();}),
            OutlinedButton.icon(icon:const Icon(Icons.calendar_month),label:Text(_fecha),onPressed:()async{
              final elegido=await showDatePicker(context:context,initialDate:dia,firstDate:DateTime(2020),lastDate:DateTime(2100));
              if(elegido!=null){setState(()=>dia=elegido);_cargar();}
            }),
            FilledButton.icon(onPressed:cargando?null:_excel,icon:const Icon(Icons.download),label:const Text('Exportar Excel')),
          ]),
          if(cargando)const LinearProgressIndicator(),
          if(error!=null)Padding(padding:const EdgeInsets.all(12),child:Text(error!,style:const TextStyle(color:Colors.red))),
          const SizedBox(height:16),
          LayoutBuilder(builder:(ctx,c){final ancho=(c.maxWidth-(c.maxWidth>620?24:12))/(c.maxWidth>620?3:2);
            return Wrap(spacing:12,runSpacing:12,children:[
              SizedBox(width:ancho,child:_monto('Ventas facturadas',resumen['total_facturado'])),
              SizedBox(width:ancho,child:_monto('Importe cobrado',resumen['ingresos_cobrados'])),
              SizedBox(width:ancho,child:_monto('Pendiente de cobro',resumen['cobros_pendientes'])),
              SizedBox(width:ancho,child:_monto('Utilidad bruta estimada',resumen['utilidad_bruta_estimada_cobrada'])),
            ]);
          }),
          const SizedBox(height:18),
          Text('Movimientos (${ventas.length})',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold,color:azul)),
          const SizedBox(height:6),
          if(ventas.isEmpty)const Padding(padding:EdgeInsets.all(24),child:Text('No hay ventas en este periodo.')),
          ...ventas.map((v)=>Card(color:claro,child:ListTile(
            title:Text('${v['cliente']??'Público General'} · ${v['origen']??'Venta directa'}'),
            subtitle:Text('${v['estado']??''} · ${v['metodo']??''} · ${v['fecha']??''}'),
            trailing:Text('\$${v['total']}',style:const TextStyle(fontWeight:FontWeight.bold,color:azul))))),
          const SizedBox(height:16),
          Text('${datos?['nota']??'Las ganancias son estimadas usando costos del catálogo.'}',style:const TextStyle(fontSize:12,color:Colors.black54)),
        ]))));
  }
}
