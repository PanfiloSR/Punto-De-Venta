"""Pruebas unitarias B4: sin red, sin credenciales y sin escritura de datos.
Ejecutar desde microservicio-python: python -m unittest discover -s tests -v
"""
import os
import unittest
from datetime import date, datetime, timezone
from decimal import Decimal
from unittest.mock import MagicMock, patch
from fastapi import HTTPException
from bson.decimal128 import Decimal128
import agente_interno as agente


def conexion(filas):
    conectar = MagicMock()
    cur = conectar.return_value.__enter__.return_value.cursor.return_value.__enter__.return_value
    cur.fetchall.return_value = filas
    return conectar, cur


def mongo(colecciones):
    cliente = MagicMock()
    db = MagicMock()
    tablas = {}
    db.__getitem__.side_effect = lambda nombre: tablas.setdefault(nombre, MagicMock())
    for nombre, filas in colecciones.items():
        db[nombre].find.return_value = filas
    return cliente, db


def preguntar(texto, conectar, rol='administrador'):
    router = agente.crear_router(conectar, lambda: None)
    return router.routes[0].endpoint(agente.Pregunta(pregunta=texto, rol=rol))


class TestB4(unittest.TestCase):
    def test_stock_bajo_por_minimo_configurado(self):
        conectar,cur = conexion([('Aceite vegetal 900 ml',Decimal('3'),Decimal('5'),'pza',None,1,'7500000000001')])
        r=preguntar('¿Qué productos tienen stock bajo?',conectar)
        self.assertIn('3 pza (mínimo 5)',r['respuesta'])
        self.assertEqual(r['datos_verificados'][0]['stock'],3)
        self.assertNotIn('proveedor_id',r['datos_verificados'][0])
        sql=cur.execute.call_args.args[0]
        self.assertIn('COALESCE(p.existencias,0)<=COALESCE(p.stock_minimo,0)',sql)
        self.assertNotIn('reservado',sql)

    def test_caducidades_proximas(self):
        conectar,cur=conexion([('Queso crema',date(2026,12,8),Decimal('22'),'pza',2,'7500000000002')])
        r=preguntar('¿Qué productos caducan durante los próximos siete días?',conectar)
        self.assertIn('2026-12-08',r['respuesta'])
        self.assertEqual(cur.execute.call_args.args[1],('proximos','proximos',7))
        self.assertIn('BETWEEN fecha.hoy AND fecha.hoy +',cur.execute.call_args.args[0])

    def test_caducidades_vencidas(self):
        conectar,cur=conexion([('Leche',date(2026,12,1),2,'pza',3,'')])
        r=preguntar('¿Qué productos ya están vencidos?',conectar)
        self.assertIn('Productos vencidos',r['respuesta'])
        self.assertEqual(cur.execute.call_args.args[1],('vencidos','vencidos',7))

    def test_caducidades_sin_resultados(self):
        conectar,_=conexion([])
        self.assertIn('No se encontraron registros',preguntar('¿Qué productos caducan?',conectar)['respuesta'])

    def test_caducidad_periodo_invalido(self):
        conectar,_=conexion([])
        with self.assertRaises(HTTPException) as e:
            preguntar('¿Qué productos caducan en 90 días?',conectar)
        self.assertEqual(e.exception.status_code,400)
        conectar.assert_not_called()

    def test_proveedor_vigente(self):
        idp='0123456789abcdef01234567'
        conectar,cur=conexion([('Aceite vegetal 900 ml',idp,4,'7500000000004')])
        cli,db=mongo({})
        db['providers'].find.return_value=[{'_id':agente.ObjectId(idp),'name':'Distribuidora de prueba','phone':'5550000000','email':'prueba@example.invalid'}]
        with patch.object(agente,'_mongo_colecciones',return_value=(cli,db)):
            r=preguntar('¿Quién es el proveedor del aceite vegetal?',conectar)
        self.assertIn('Distribuidora de prueba',r['respuesta'])
        self.assertEqual(cur.execute.call_args.args[1],('%aceite vegetal%','aceite vegetal'))
        cli.close.assert_called_once()

    def test_proveedor_sin_asignar(self):
        conectar,_=conexion([('Aceite',None,5,'')])
        with patch.object(agente,'_mongo_colecciones') as m:
            r=preguntar('¿Quién es el proveedor del aceite?',conectar)
        self.assertIn('sin proveedor asignado',r['respuesta'])
        m.assert_not_called()

    def test_borrador_agrupado_sin_envio(self):
        idp='0123456789abcdef01234567'
        conectar,cur=conexion([('Aceite',3,5,'pza',idp,6,'7500000000006'),('Arroz',2,4,'kg',idp,7,'7500000000007'),('Leche',0,0,'pza',None,8,'')])
        with patch.object(agente,'_proveedores_vigentes',return_value={idp:{'nombre':'Proveedor de prueba','telefono':'','correo':''}}):
            r=preguntar('Prepara un borrador de pedido para los proveedores de los productos con stock bajo.',conectar)
        self.assertEqual(len(r['datos_verificados']),2)
        self.assertEqual(r['datos_verificados'][0]['productos'][0]['cantidad_sugerida'],7)
        self.assertEqual(r['datos_verificados'][0]['productos'][1]['cantidad_sugerida'],6)
        self.assertIsNone(r['datos_verificados'][1]['proveedor'])
        self.assertEqual(r['datos_verificados'][1]['productos'][0]['cantidad_sugerida'],0)
        self.assertIn('No se creó ni se envió ningún pedido',r['respuesta'])
        self.assertTrue(cur.execute.call_args.args[0].lstrip().startswith('SELECT'))

    def test_pedido_no_se_envia(self):
        conectar,_=conexion([])
        r=preguntar('Envía el pedido al proveedor',conectar)
        self.assertIn('no envío pedidos',r['respuesta'])
        conectar.assert_not_called()

    def test_ventas_federadas_sin_duplicados(self):
        ahora=datetime.now(timezone.utc)
        conectar,cur=conexion([('pg-request','Pagado',Decimal('10.10'),ahora),('fiado-pg','Fiado',Decimal('20.00'),ahora)])
        cli,db=mongo({})
        db['sales'].find.return_value=[{'_id':'copia','request_id':'pg-request','estatus':'Pagado','total':10.1}, {'_id':'historica','estatus':'Pagado','total':Decimal128('5.25')}]
        with patch.object(agente,'_mongo_colecciones',return_value=(cli,db)):
            r=preguntar('¿Cuánto se ha vendido durante los últimos siete días?',conectar,rol='consultor')
        d=r['datos_verificados']
        self.assertEqual(d['cantidad_ventas'],3)
        self.assertEqual(d['total_facturado'],35.35)
        self.assertEqual(d['total_cobrado'],15.35)
        self.assertEqual(d['desglose_fuentes']['MongoDB_historico_no_duplicado'],1)
        self.assertIn('7 días',r['respuesta'])
        cli.close.assert_called_once()

    def test_cuentas_federadas_sin_duplicar_solicitudes_o_ventas(self):
        conectar,_=conexion([('MONGO:migrada','Apartado','Preparado',Decimal('10'),None),('fiado-pg','Fiado','Entregado',Decimal('20'),12),('fiado-pagado','Fiado','Pagado',Decimal('50'),13)])
        cli,db=mongo({})
        db['solicitudes'].find.return_value=[{'_id':'migrada','tipo':'Apartado','estatus':'Pendiente','total':10}, {'_id':'sol1','tipo':'Apartado','estatus':'Pendiente','total':Decimal128('15.25')},{'_id':'sol2','tipo':'Fiado','estatus':'Entregado','total':30,'venta_id':'vinculada'}]
        db['sales'].find.return_value=[{'_id':'vinculada','estatus':'Fiado','total':30},{'_id':'directa','estatus':'Fiado','total':Decimal128('5.75')}]
        with patch.object(agente,'_mongo_colecciones',return_value=(cli,db)):
            r=preguntar('¿Cuántos apartados están pendientes?',conectar)
            r2=preguntar('¿Cuánto dinero está pendiente de cobrar en fiados?',conectar)
        for result in (r,r2):
            d=result['datos_verificados']
            self.assertEqual(d['apartados_pendientes_de_entrega_o_pago']['cantidad'],2)
            self.assertEqual(d['apartados_pendientes_de_entrega_o_pago']['importe_comprometido'],25.25)
            self.assertEqual(d['fiados_entregados_pendientes']['cantidad'],3)
            self.assertEqual(d['fiados_entregados_pendientes']['saldo_sin_abonos_registrados'],55.75)
            self.assertEqual(d['fiados_liquidados_registrados']['cantidad'],1)
            self.assertIn('abonos parciales',result['respuesta'])

    def test_rol_vendedor_sin_finanzas(self):
        conectar,_=conexion([])
        for texto in ('¿Cuánto se ha vendido?', '¿Cuántos apartados están pendientes?', '¿Cuánto dinero está pendiente de cobrar en fiados?'):
            with self.subTest(texto=texto),self.assertRaises(HTTPException) as e:
                preguntar(texto,conectar,'vendedor')
            self.assertEqual(e.exception.status_code,403)
        conectar.assert_not_called()

    def test_rol_proveedores_restringidos(self):
        conectar,_=conexion([])
        for rol in ('vendedor','empleado','consultor'):
            for texto in ('¿Quién es el proveedor del aceite?', 'Prepara un borrador de pedido'):
                with self.subTest(rol=rol,texto=texto),self.assertRaises(HTTPException) as e:
                    preguntar(texto,conectar,rol)
                self.assertEqual(e.exception.status_code,403)
        conectar.assert_not_called()

    def test_rol_no_autorizado(self):
        conectar,_=conexion([])
        with self.assertRaises(HTTPException) as e:
            preguntar('¿Qué productos caducan?',conectar,'cliente')
        self.assertEqual(e.exception.status_code,403)
        conectar.assert_not_called()

    def test_error_financiero_controlado_sin_secretos(self):
        conectar,_=conexion([])
        conectar.side_effect=RuntimeError('dato privado de prueba')
        with self.assertRaises(HTTPException) as e:
            preguntar('¿Cuántos apartados están pendientes?',conectar)
        self.assertEqual(e.exception.status_code,503)
        self.assertIn('resumen_cuentas',e.exception.detail)
        self.assertNotIn('dato privado',e.exception.detail)

    def test_importe_invalido_no_se_vuelve_cero(self):
        for valor in (None,'no numerico','NaN'):
            with self.subTest(valor=valor),self.assertRaises(ValueError):
                agente._importe(valor)

    def test_groq_sigue_seleccionando_herramienta_de_busqueda(self):
        conectar,cur=conexion([('Arroz','Marca','Abarrotes',Decimal('25.50'),Decimal('33'),'pza',9,'7500000000009')])
        groq=MagicMock()
        groq.return_value.chat.completions.create.return_value.choices[0].message.model_dump.return_value={'tool_calls':[{'function':{'name':'buscar_productos','arguments':'{"busqueda":"arroz"}'}}]}
        with patch.object(agente,'Groq',groq),patch.dict(os.environ,{'GROQ_API_KEY':'clave-ficticia'}):
            r=preguntar('¿Cuántas unidades de arroz hay?',conectar)
        self.assertIn('33 pza disponibles',r['respuesta'])
        self.assertEqual(cur.execute.call_args.args[1],('%arroz%','%arroz%','arroz'))
        groq.assert_called_once()

    def test_proveedores_homonimos_no_se_fusionan(self):
        idp='0123456789abcdef01234567'
        conectar,_=conexion([('Aceite',None,10,'7500000000010'),('Aceite',idp,11,'7500000000011')])
        with patch.object(agente,'_proveedores_vigentes',return_value={idp:{'nombre':'Proveedor de prueba','telefono':'','correo':''}}):
            r=preguntar('¿Quién es el proveedor del aceite?',conectar)
        self.assertEqual(len(r['datos_verificados']),2)
        self.assertIn('pg:10; código de barras: 7500000000010',r['respuesta'])
        self.assertIn('pg:11; código de barras: 7500000000011',r['respuesta'])
        self.assertIsNone(r['datos_verificados'][0]['proveedor'])
        self.assertEqual(r['datos_verificados'][1]['proveedor']['nombre'],'Proveedor de prueba')

    def test_proveedor_por_id_exacto(self):
        conectar,cur=conexion([('Aceite',None,10,'')])
        r=preguntar('¿Quién es el proveedor del producto pg:10?',conectar)
        self.assertIn('pg:10; código de barras: no registrado',r['respuesta'])
        self.assertIn('p.id::text = %s',cur.execute.call_args.args[0])
        self.assertEqual(cur.execute.call_args.args[1],('10',))

    def test_busqueda_por_codigo_exacto(self):
        conectar,cur=conexion([('Arroz','Marca','Abarrotes',20,11,'pza',12,'7500000000012')])
        with patch.object(agente,'Groq') as groq:
            r=preguntar('¿Cuántas unidades hay del código de barras 7500000000012?',conectar)
            groq.assert_not_called()
        self.assertIn('pg:12; código de barras: 7500000000012',r['respuesta'])
        self.assertIn('p.codigo_barras = %s',cur.execute.call_args.args[0])
        self.assertEqual(cur.execute.call_args.args[1],('7500000000012',))

    def test_busqueda_por_id_exacto(self):
        conectar,cur=conexion([('Arroz','Marca','Abarrotes',20,11,'pza',12,'')])
        r=preguntar('¿Cuántas unidades hay del producto pg:12?',conectar)
        self.assertIn('11 pza disponibles',r['respuesta'])
        self.assertEqual(cur.execute.call_args.args[1],('12',))

    def test_groq_no_puede_ejecutar_herramienta_prohibida(self):
        conectar,_=conexion([])
        groq=MagicMock()
        groq.return_value.chat.completions.create.return_value.choices[0].message.model_dump.return_value={'tool_calls':[{'function':{'name':'resumen_ventas','arguments':'{"dias":7}'}}]}
        with patch.object(agente,'Groq',groq),patch.dict(os.environ,{'GROQ_API_KEY':'clave-ficticia'}),self.assertRaises(HTTPException) as e:
            preguntar('Consulta información restringida',conectar,'empleado')
        self.assertEqual(e.exception.status_code,403)
        conectar.assert_not_called()


if __name__ == '__main__':
    unittest.main()
