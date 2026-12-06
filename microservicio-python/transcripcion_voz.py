"""B5: audio PCM16 mono a WAV, transcripción sin guardar archivos."""
import io
import os
import wave
from fastapi import APIRouter, Depends, HTTPException, Request
from starlette.concurrency import run_in_threadpool
from groq import Groq

MAX_BYTES = 960000


def convertir_wav(audio: bytes) -> bytes:
    if len(audio) < 1600 or len(audio) > MAX_BYTES or len(audio) % 2:
        raise ValueError('Audio inválido o demasiado largo.')
    destino = io.BytesIO()
    with wave.open(destino, 'wb') as archivo:
        archivo.setnchannels(1)
        archivo.setsampwidth(2)
        archivo.setframerate(16000)
        archivo.writeframes(audio)
    return destino.getvalue()


def transcribir(audio: bytes) -> str:
    try:
        wav = convertir_wav(audio)
    except ValueError as exc:
        raise HTTPException(400, str(exc)) from exc
    clave = os.getenv('GROQ_API_KEY')
    if not clave:
        raise HTTPException(503, 'Falta configurar Groq en FastAPI.')
    try:
        with Groq(api_key=clave, timeout=40.0, max_retries=0) as cliente:
            resultado = cliente.audio.transcriptions.create(
                file=('pregunta.wav', wav, 'audio/wav'),
                model='whisper-large-v3-turbo', language='es',
                response_format='json', temperature=0,
            )
        texto = resultado.text.strip()
    except Exception as exc:
        raise HTTPException(502, 'Groq no pudo transcribir el audio.') from exc
    if not texto:
        raise HTTPException(422, 'No se reconoció ninguna palabra.')
    return texto


def crear_router_voz(verificar_servicio):
    router = APIRouter()

    @router.post('/agente/voz', dependencies=[Depends(verificar_servicio)])
    async def voz(request: Request):
        if request.headers.get('content-type', '').split(';')[0] != 'application/octet-stream':
            raise HTTPException(415, 'Formato de audio no admitido.')
        audio = bytearray()
        async for bloque in request.stream():
            if len(audio) + len(bloque) > MAX_BYTES:
                raise HTTPException(413, 'Audio demasiado largo.')
            audio.extend(bloque)
        texto = await run_in_threadpool(transcribir, bytes(audio))
        return {'texto': texto}

    return router
