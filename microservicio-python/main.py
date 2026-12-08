import logging
import os
import secrets
import threading
from contextlib import asynccontextmanager
from pathlib import Path

import psycopg
from dotenv import load_dotenv
from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.encoders import jsonable_encoder
from pydantic import BaseModel, Field
from pymongo import MongoClient

from embeddings import generar_embedding
from sincronizacion_automatica import (crear_hilo, estado_sincronizacion, ejecutar_y_registrar)
import asyncio
import contextlib
from seguridad import crear_agente
from seguridad.dbwatcher import vigilar_bd
from seguridad.router import crear_router as crear_router_seguridad

BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")
# Local: reutilizar MONGO_URI del backend sin sobreescribir .env de Python.
load_dotenv(BASE_DIR.parent / "backend" / ".env", override=False)
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("punto_de_venta")


def verificar_servicio(x_internal_api_key: str | None = Header(default=None)):
    esperado = os.getenv("INTERNAL_API_KEY", "")
    if not esperado or not x_internal_api_key or not secrets.compare_digest(
        esperado, x_internal_api_key
    ):
        raise HTTPException(status_code=401, detail="Acceso no autorizado")


def conectar():
    cert_file = os.getenv("PGSSLROOTCERT", "").strip()
    if not cert_file:
        certs_dir = BASE_DIR.parent / "backend" / "certs"
        certificados = sorted(
            p for p in certs_dir.glob("*")
            if p.is_file() and p.suffix.lower() in (".crt", ".pem", ".cer")
        )
        if not certificados:
            raise FileNotFoundError(f"No se encontró certificado SSL en {certs_dir}")
        cert_file = str(certificados[0])
    return psycopg.connect(
        host=os.environ["PGHOST"],
        port=int(os.getenv("PGPORT", "5432")),
        dbname=os.environ["PGDATABASE"],
        user=os.environ["PGUSER"],
        password=os.environ["PGPASSWORD"],
        sslmode="verify-ca",
        sslrootcert=cert_file,
        connect_timeout=15,
    )


def conectar_mongo():
    uri = os.getenv("MONGO_URI") or os.getenv("MONGODB_URI")
    if not uri:
        raise RuntimeError("Falta MONGO_URI en .env")
    return MongoClient(uri, serverSelectionTimeoutMS=15000, connectTimeoutMS=15000)


agente_seguridad = crear_agente(conectar)


@asynccontextmanager
async def lifespan(app):
    detener = threading.Event()
    hilo = None
    if os.getenv("SYNC_VECTORES_HABILITADA", "false").lower() == "true":
        hilo = crear_hilo(conectar, detener)
        logger.info("Sincronización automática de vectores iniciada (cada %s s)",
                    os.getenv("SYNC_VECTORES_INTERVALO", "30"))

    tarea_bd = None
    if agente_seguridad.config.dbwatcher_habilitado:
        tarea_bd = asyncio.create_task(vigilar_bd(agente_seguridad, conectar))

    try:
        yield
    finally:
        detener.set()
        if hilo:
            hilo.join(timeout=3)
        if tarea_bd:
            tarea_bd.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await tarea_bd
        agente_seguridad.cerrar()


app = FastAPI(
    title="Punto de Venta - Microservicio Python",
    description="API REST de productos e IA con búsqueda semántica",
    version="1.3.0",
    lifespan=lifespan,
)


class ConsultaSemantica(BaseModel):
    consulta: str = Field(min_length=2, max_length=300)
    limite: int = Field(default=5, ge=1, le=20)


@app.get("/")
def inicio():
    return {"servicio": "Microservicio Python", "estado": "activo", "version": "1.3.0"}


@app.get("/salud")
def salud():
    try:
        with conectar() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1")
                resultado = cur.fetchone()[0]
        return {"api": "activa", "postgresql": "conectado", "resultado": resultado}
    except Exception:
        logger.exception("Falló conexión con PostgreSQL")
        raise HTTPException(status_code=503, detail="No hay conexion con PostgreSQL")


@app.get("/productos/total", dependencies=[Depends(verificar_servicio)])
def total_productos():
    try:
        with conectar() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT COUNT(*) FROM public.productos")
                total = cur.fetchone()[0]
        return {"total": total, "base_de_datos": "Supabase"}
    except Exception:
        logger.exception("Falló conteo de productos")
        raise HTTPException(status_code=503, detail="No se pudo consultar el catalogo")


@app.get("/productos", dependencies=[Depends(verificar_servicio)])
def listar_productos():
    try:
        with conectar() as conn:
            with conn.cursor() as cur:
                cur.execute("""
                    SELECT to_jsonb(p) - 'purchase_price' - 'precio_compra'
                           - 'costo' - 'costo_unitario' - 'proveedor_catalogo_id'
                    FROM public.productos AS p
                    ORDER BY id LIMIT 500
                """)
                productos = [fila[0] for fila in cur.fetchall()]
        return jsonable_encoder({"total": len(productos), "productos": productos})
    except Exception:
        logger.exception("Falló listado de productos")
        raise HTTPException(status_code=503, detail="No se pudo consultar el catalogo")


@app.post("/busqueda/semantica", dependencies=[Depends(verificar_servicio)])
def busqueda_semantica(datos: ConsultaSemantica):
    cliente = None
    try:
        vector = generar_embedding(datos.consulta.strip())
        if len(vector) != 384:
            raise RuntimeError("El modelo no generó 384 dimensiones")
        cliente = conectar_mongo()
        coleccion = cliente[os.getenv("MONGO_DB_NAME", "punto_de_venta")]["productos_vectores"]
        resultados = list(coleccion.aggregate([
            {"$vectorSearch": {
                "index": "vector_index", "path": "embedding",
                "queryVector": vector, "numCandidates": min(220, datos.limite * 20),
                "limit": datos.limite,
            }},
            {"$project": {
                "_id": 0, "producto_id": 1, "nombre": 1, "categoria": 1,
                "marca": 1, "texto": 1,
                "similitud": {"$meta": "vectorSearchScore"},
            }},
        ]))
        return {
            "exito": True, "consulta": datos.consulta, "total": len(resultados),
            "modelo": "sentence-transformers/all-MiniLM-L6-v2", "dimensiones": 384,
            "productos": resultados,
        }
    except Exception:
        logger.exception("Error en búsqueda semántica")
        raise HTTPException(status_code=503, detail="No se pudo realizar la busqueda vectorial")
    finally:
        if cliente is not None:
            cliente.close()


# Diagnóstico seguro, disponible solo con la clave entre microservicios.
@app.get("/sync-vectores/estado", dependencies=[Depends(verificar_servicio)])
def estado_vectores():
    estado = estado_sincronizacion()
    estado["habilitada_configuracion"] = (
        os.getenv("SYNC_VECTORES_HABILITADA", "false").lower() == "true"
    )
    estado["intervalo_segundos"] = int(os.getenv("SYNC_VECTORES_INTERVALO", "30"))
    return estado


@app.post("/sync-vectores/ejecutar", dependencies=[Depends(verificar_servicio)])
def sincronizar_vectores_ahora():
    """Una ejecución manual protegida, para diagnóstico. No modifica inventario."""
    try:
        uri = os.getenv("MONGO_URI") or os.getenv("MONGODB_URI")
        resultado = ejecutar_y_registrar(
            conectar, uri, os.getenv("MONGO_DB_NAME", "punto_de_venta")
        )
        return {"exito": True, "resultado": resultado}
    except Exception:
        raise HTTPException(503, "Falló la sincronización; consulta los logs del servidor")


# Agente interno Groq: solo inventario en modo lectura
from agente_interno import crear_router
app.include_router(crear_router(conectar, verificar_servicio))

# B5: transcripción protegida, independiente del agente de texto.
from transcripcion_voz import crear_router_voz
app.include_router(crear_router_voz(verificar_servicio))

# Q4: agente de seguridad y monitoreo.
app.include_router(crear_router_seguridad(agente_seguridad, verificar_servicio))
