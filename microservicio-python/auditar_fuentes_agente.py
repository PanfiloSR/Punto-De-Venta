"""Auditoría B4 de solo lectura. No imprime URIs, claves, datos de clientes ni trazas."""
import json
import os
from pathlib import Path
from dotenv import dotenv_values
import main
from agente_interno import _ventas_federadas, _cuentas_federadas, _mongo_colecciones


def comprobar(nombre, accion):
    try:
        resultado = accion()
        print(f'\n[OK] {nombre}')
        print(json.dumps(resultado, ensure_ascii=False, indent=2, default=str))
        return True
    except Exception as exc:
        print(f'\n[ERROR] {nombre}: {type(exc).__name__}; SQLSTATE={getattr(exc, "sqlstate", None)}')
        return False


def revisar_configuracion():
    carpeta = Path(__file__).resolve().parent
    env_node = dotenv_values(carpeta.parent / 'backend' / '.env')
    uri_node = env_node.get('MONGO_URI') or env_node.get('MONGODB_URI')
    uri_python = os.getenv('MONGO_URI') or os.getenv('MONGODB_URI')
    return {
        'mongo_uri_configurada': bool(uri_python),
        'uri_python_coincide_con_backend_env': (uri_node == uri_python) if uri_node else 'No verificable',
        'mongo_db_name_configurado': bool(os.getenv('MONGO_DB_NAME')),
        'postgres_configurado': all(bool(os.getenv(k)) for k in ('PGHOST','PGDATABASE','PGUSER','PGPASSWORD')),
        'groq_configurado': bool(os.getenv('GROQ_API_KEY')),
    }


def comprobar_pg():
    with main.conectar() as conn, conn.cursor() as cur:
        cur.execute('''SELECT (SELECT COUNT(*) FROM public.productos WHERE activo=TRUE),
                       (SELECT COUNT(*) FROM public.ventas_pg),
                       (SELECT COUNT(*) FROM public.reservas_pg),
                       (SELECT COUNT(*) FROM public.proveedores_catalogo_pg)''')
        p,v,r,prov=cur.fetchone()
    return {'productos_activos':p,'ventas_pg':v,'reservas_pg':r,'proveedores_catalogo_pg':prov}


def comprobar_mongo():
    cliente, db = _mongo_colecciones()
    try:
        # Los nombres de colecciones son públicos en el código; no leer documentos personales.
        presentes = set(db.list_collection_names())
        return {k: {'existe': k in presentes, 'cantidad': db[k].count_documents({})}
                for k in ('sales','solicitudes','providers')}
    finally:
        cliente.close()


if __name__ == '__main__':
    resultados = []
    for nombre, accion in (
        ('Configuración sin secretos', revisar_configuracion),
        ('PostgreSQL: tablas y conteos', comprobar_pg),
        ('MongoDB: colecciones y conteos', comprobar_mongo),
        ('Ventas de los últimos 7 días', lambda: _ventas_federadas(main.conectar, 7)),
        ('Resumen de fiados y apartados', lambda: _cuentas_federadas(main.conectar)),
    ):
        resultados.append(comprobar(nombre, accion))
    print(f'\nResultado: {sum(resultados)}/{len(resultados)} comprobaciones ejecutadas sin excepción.')
    raise SystemExit(0 if all(resultados) else 1)
