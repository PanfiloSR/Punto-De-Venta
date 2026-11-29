
from functools import lru_cache
from sentence_transformers import SentenceTransformer

MODELO = "sentence-transformers/all-MiniLM-L6-v2"


@lru_cache(maxsize=1)
def obtener_modelo():
    return SentenceTransformer(MODELO)


def generar_embedding(texto: str) -> list[float]:
    modelo = obtener_modelo()

    vector = modelo.encode(
        texto,
        normalize_embeddings=True
    )

    return vector.tolist()


if __name__ == "__main__":
    texto = "Leche entera de un litro"
    vector = generar_embedding(texto)

    print("Texto:", texto)
    print("Dimensiones:", len(vector))
    print("Primeros valores:", vector[:5])
