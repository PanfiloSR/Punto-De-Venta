"""Verificar cambios vectoriales y estado de sincronización (solo lectura)."""
import os
from dotenv import load_dotenv
from pathlib import Path
from pymongo import MongoClient

base = Path(__file__).resolve().parent
load_dotenv(base / '.env')
load_dotenv(base.parent / 'backend' / '.env', override=False)
uri = os.getenv('MONGO_URI') or os.getenv('MONGODB_URI')
if not uri:
    raise SystemExit('Falta MONGO_URI')
with MongoClient(uri, serverSelectionTimeoutMS=15000) as client:
    col = client[os.getenv('MONGO_DB_NAME','punto_de_venta')]['productos_vectores']
    total = col.count_documents({})
    print('Vectores en MongoDB:',total)
    print('Ultimas modificaciones:')
    for p in col.find({}, {'_id':0,'producto_id':1,'nombre':1,'marca':1,'categoria':1,'actualizado_en':1,'huella_texto':1}).sort('actualizado_en',-1).limit(6):
        print(p)
    print('Indice:',[(i['name'],i.get('status')) for i in col.list_search_indexes()])
