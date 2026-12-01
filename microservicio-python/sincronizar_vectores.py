"""Sincroniza los productos de Supabase hacia MongoDB Atlas para búsqueda semántica.

Ejecutar desde microservicio-python:
    python sincronizar_vectores.py

No altera inventario, ventas ni colecciones existentes.
"""

import os
from datetime import datetime, timezone
from pathlib import Path

from dotenv import load_dotenv
from pymongo import MongoClient, UpdateOne

from embeddings import obtener_modelo
from main import conectar

BASE_DIR = Path(__file__).resolve().parent
load_dotenv(BASE_DIR / ".env")
# Reutiliza la conexión ya configurada en el backend Node.js.
load_dotenv(BASE_DIR.parent / "backend" / ".env", override=False)

DB_NAME = os.getenv("MONGO_DB_NAME", "punto_de_venta")
COLECCION = "productos_vectores"
MODELO = "sentence-transformers/all-MiniLM-L6-v2"


def campo(producto, *nombres):
    for nombre in nombres:
        valor = producto.get(nombre)
        if valor is not None and str(valor).strip():
            return str(valor).strip()
    return ""


def preparar(producto):
    identificador = campo(producto, "id", "producto_id", "_id")
    nombre = campo(producto, "nombre", "name", "nombre_producto", "titulo", "producto")
    categoria = campo(producto, "categoria", "categoria_nombre", "category", "tipo")
    marca = campo(producto, "marca", "brand")
    descripcion = campo(producto, "descripcion", "description", "detalle", "detalles")
    unidad = campo(producto, "unidad", "unidad_medida", "presentacion")

    if not identificador:
        raise ValueError("Un producto no tiene columna 'id' reconocible.")
    if not nombre:
        raise ValueError(
            f"El producto {identificador} no tiene nombre reconocible. "
            f"Columnas disponibles: {', '.join(producto.keys())}"
        )

    texto = ". ".join(
        parte for parte in (
            f"Producto: {nombre}",
            f"Categoría: {categoria}" if categoria else "",
            f"Marca: {marca}" if marca else "",
            f"Descripción: {descripcion}" if descripcion else "",
            f"Presentación: {unidad}" if unidad else "",
        ) if parte
    )

    return {
        "producto_id": identificador,
        "nombre": nombre,
        "categoria": categoria,
        "marca": marca,
        "texto": texto,
    }


def main():
    uri = os.getenv("MONGO_URI") or os.getenv("MONGODB_URI")
    if not uri:
        raise RuntimeError(
            "No se encontró MONGO_URI. Debe existir en backend/.env o microservicio-python/.env."
        )

    print("1. Leyendo productos de Supabase...")
    with conectar() as conexion:
        with conexion.cursor() as cursor:
            cursor.execute("SELECT to_jsonb(p) FROM public.productos AS p ORDER BY id")
            filas = [fila[0] for fila in cursor.fetchall()]

    if not filas:
        raise RuntimeError("Supabase devolvió 0 productos. No se modificará MongoDB.")

    productos = [preparar(fila) for fila in filas]
    ids = [p["producto_id"] for p in productos]
    if len(ids) != len(set(ids)):
        raise RuntimeError("Existen IDs duplicados. Sincronización cancelada.")
    print(f"   Productos encontrados: {len(productos)}")

    print("2. Generando vectores de 384 dimensiones...")
    modelo = obtener_modelo()
    vectores = modelo.encode(
        [producto["texto"] for producto in productos],
        batch_size=32,
        normalize_embeddings=True,
        show_progress_bar=True,
    )
    if len(vectores[0]) != 384:
        raise RuntimeError("El modelo no generó vectores de 384 dimensiones.")

    print("3. Conectando a MongoDB Atlas...")
    cliente = MongoClient(uri, serverSelectionTimeoutMS=20000)
    try:
        cliente.admin.command("ping")
        coleccion = cliente[DB_NAME][COLECCION]
        coleccion.create_index("producto_id", unique=True)
        fecha = datetime.now(timezone.utc)

        operaciones = [
            UpdateOne(
                {"producto_id": producto["producto_id"]},
                {
                    "$set": {
                        **producto,
                        "embedding": vector.tolist(),
                        "modelo_embedding": MODELO,
                        "actualizado_en": fecha,
                    }
                },
                upsert=True,
            )
            for producto, vector in zip(productos, vectores)
        ]
        resultado = coleccion.bulk_write(operaciones, ordered=False)
        total = coleccion.count_documents({})

        print("\nSINCRONIZACION COMPLETA")
        print(f"Base de datos: {DB_NAME}")
        print(f"Colección: {COLECCION}")
        print(f"Productos leídos de Supabase: {len(productos)}")
        print(f"Insertados nuevos: {resultado.upserted_count}")
        print(f"Actualizados: {resultado.modified_count}")
        print(f"Documentos totales en colección: {total}")
        print("Dimensiones de cada vector: 384")
        print("Nota: no se eliminaron documentos antiguos ni se modificó el inventario.")
    finally:
        cliente.close()


if __name__ == "__main__":
    main()
