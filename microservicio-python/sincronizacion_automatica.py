"""Sincronización periódica de catálogo activo PostgreSQL -> MongoDB Vector Search.

No modifica ventas ni inventario. Actualiza embeddings solo si cambian los
campos descriptivos del producto y elimina vectores de productos inactivos.
"""

import hashlib
import logging
import os
import threading
import time
from datetime import datetime, timezone

from pymongo import MongoClient, UpdateOne
from embeddings import obtener_modelo

logger = logging.getLogger("punto_de_venta.sync")
COLECCION = "productos_vectores"
MODELO = "sentence-transformers/all-MiniLM-L6-v2"
_ESTADO_LOCK = threading.Lock()
_EJECUCION_LOCK = threading.Lock()
_ESTADO = {
    "activo": False,
    "hilo_vivo": False,
    "ultima_ejecucion": None,
    "ultimo_exito": None,
    "ultimo_error": None,
    "ultimo_resultado": None,
    "ejecuciones": 0,
}

def estado_sincronizacion():
    with _ESTADO_LOCK:
        return dict(_ESTADO)

def _actualizar_estado(**campos):
    with _ESTADO_LOCK:
        _ESTADO.update(campos)

def ejecutar_y_registrar(conectar_postgres, mongo_uri, mongo_db="punto_de_venta"):
    """Ejecuta un ciclo y guarda resultados visibles para diagnóstico."""
    ahora = datetime.now(timezone.utc).isoformat()
    _actualizar_estado(ultima_ejecucion=ahora, ultimo_error=None)
    try:
        with _EJECUCION_LOCK:
            resultado = sincronizar_una_vez(conectar_postgres, mongo_uri, mongo_db)
        _actualizar_estado(
            ultimo_exito=datetime.now(timezone.utc).isoformat(),
            ultimo_resultado=resultado,
            ultimo_error=None,
            ejecuciones=estado_sincronizacion()["ejecuciones"] + 1,
        )
        logger.info("Sincronización vectorial OK: %s", resultado)
        return resultado
    except Exception as exc:
        _actualizar_estado(ultimo_error=f"{type(exc).__name__}: {exc}")
        logger.exception("Error al sincronizar vectores")
        raise



def preparar(row):
    producto_id, nombre, descripcion, categoria, marca, unidad = row
    nombre = str(nombre or "").strip()
    if not nombre:
        raise ValueError(f"Producto {producto_id} sin nombre; sincronización cancelada")
    categoria = str(categoria or "").strip()
    marca = str(marca or "").strip()
    descripcion = str(descripcion or "").strip()
    unidad = str(unidad or "").strip()
    texto = ". ".join(x for x in [
        f"Producto: {nombre}",
        f"Categoría: {categoria}" if categoria else "",
        f"Marca: {marca}" if marca else "",
        f"Descripción: {descripcion}" if descripcion else "",
        f"Presentación: {unidad}" if unidad else "",
    ] if x)
    # El hash incluye también los metadatos; nunca incluye existencias/precios.
    huella = hashlib.sha256(texto.encode("utf-8")).hexdigest()
    return {
        "producto_id": str(producto_id), "nombre": nombre,
        "categoria": categoria, "marca": marca,
        "texto": texto, "huella_texto": huella,
    }


def sincronizar_una_vez(conectar_postgres, mongo_uri, mongo_db="punto_de_venta"):
    if not mongo_uri:
        raise RuntimeError("Falta MONGO_URI para sincronizar vectores")

    # La base de datos relacional es la fuente de verdad.
    with conectar_postgres() as conexion:
        with conexion.cursor() as cur:
            cur.execute("""
                SELECT p.id, p.nombre, p.descripcion, c.nombre, m.nombre,
                       p.unidad_codigo
                  FROM public.productos AS p
             LEFT JOIN public.categorias AS c ON c.id = p.categoria_id
             LEFT JOIN public.marcas AS m ON m.id = p.marca_id
                 WHERE p.activo = TRUE
              ORDER BY p.id
            """)
            filas = cur.fetchall()
    if not filas:
        raise RuntimeError("El catálogo activo está vacío. No se borrarán vectores.")

    productos = [preparar(f) for f in filas]
    ids = [p["producto_id"] for p in productos]
    if len(set(ids)) != len(ids):
        raise RuntimeError("Hay IDs duplicados en PostgreSQL. No se modifican vectores.")

    with MongoClient(mongo_uri, serverSelectionTimeoutMS=15000) as cliente:
        cliente.admin.command("ping")
        coleccion = cliente[mongo_db][COLECCION]
        coleccion.create_index("producto_id", unique=True)
        anteriores = {
            str(d["producto_id"]): d
            for d in coleccion.find(
                {"producto_id": {"$in": ids}},
                {"producto_id": 1, "huella_texto": 1, "modelo_embedding": 1,
                 "embedding": 1}
            )
        }
        cambiados = [
            p for p in productos
            if (
                p["producto_id"] not in anteriores
                or anteriores[p["producto_id"]].get("huella_texto") != p["huella_texto"]
                or anteriores[p["producto_id"]].get("modelo_embedding") != MODELO
                or len(anteriores[p["producto_id"]].get("embedding") or []) != 384
            )
        ]
        if cambiados:
            modelo = obtener_modelo()
            vectores = modelo.encode(
                [p["texto"] for p in cambiados],
                batch_size=32,
                normalize_embeddings=True,
                show_progress_bar=False,
            )
            operaciones = []
            fecha = datetime.now(timezone.utc)
            for producto, vector in zip(cambiados, vectores):
                numeros = vector.tolist()
                if len(numeros) != 384:
                    raise RuntimeError("El modelo no generó 384 dimensiones")
                operaciones.append(UpdateOne(
                    {"producto_id": producto["producto_id"]},
                    {"$set": {**producto, "embedding": numeros,
                              "modelo_embedding": MODELO, "actualizado_en": fecha}},
                    upsert=True,
                ))
            coleccion.bulk_write(operaciones, ordered=False)

        # Un borrado en el punto de venta cambia activo=FALSE.
        # Se eliminan solo los documentos de esta colección vectorial.
        eliminados = coleccion.delete_many({"producto_id": {"$nin": ids}}).deleted_count
        return {"activos": len(productos), "recalculados": len(cambiados),
                "retirados": eliminados}


def iniciar_sincronizacion(conectar_postgres, detener):
    """Función de hilo: una sincronización al arrancar y después cada N segundos."""
    try:
        segundos = max(15, int(os.getenv("SYNC_VECTORES_INTERVALO", "30")))
    except ValueError:
        segundos = 30
    mongo_uri = os.getenv("MONGO_URI") or os.getenv("MONGODB_URI")
    mongo_db = os.getenv("MONGO_DB_NAME", "punto_de_venta")
    _actualizar_estado(activo=True, hilo_vivo=True)
    logger.info("Hilo de sincronización iniciado; intervalo=%s segundos", segundos)
    try:
        if not mongo_uri:
            _actualizar_estado(ultimo_error="Falta MONGO_URI")
            logger.error("Sincronización automática desactivada: falta MONGO_URI")
            return
        while not detener.is_set():
            try:
                ejecutar_y_registrar(conectar_postgres, mongo_uri, mongo_db)
            except Exception:
                pass  # El error queda visible en /sync-vectores/estado
            detener.wait(segundos)
    finally:
        _actualizar_estado(activo=False, hilo_vivo=False)


def crear_hilo(conectar_postgres, detener: threading.Event):
    hilo = threading.Thread(
        target=iniciar_sincronizacion,
        args=(conectar_postgres, detener),
        name="sync-vectores",
        daemon=True,
    )
    hilo.start()
    return hilo
