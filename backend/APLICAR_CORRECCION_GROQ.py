from pathlib import Path
from datetime import datetime
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parent
candidates = [root/'backend'/'routes'/'cliente.routes.js', root/'routes'/'cliente.routes.js', Path(r'C:\Users\Brand\Downloads\Punto-De-Venta\backend\routes\cliente.routes.js')]
file = next((p for p in candidates if p.is_file()), None)
if file is None:
    print('ERROR: No se encontro backend/routes/cliente.routes.js. Ejecuta el script desde la carpeta del proyecto o copia el archivo .py a backend.')
    sys.exit(1)
s = file.read_text(encoding='utf-8')
needle = '  const catalogo = productos.map((p) => ({'
if 'const listaParaGroq = productos' in s:
    print('La correccion ya esta aplicada:', file)
    sys.exit(0)
if needle not in s:
    print('ERROR: Esta version de cliente.routes.js tiene una estructura diferente. No se modifico nada.')
    sys.exit(1)
helper = '''  // Para evitar peticiones demasiado grandes, enviamos hasta 40 productos relevantes.
  // La busqueda se hace sobre el catalogo completo de PostgreSQL, sin modificarlo.
  const normalizar = (t) => String(t || '')
    .normalize('NFD').replace(/[\\u0300-\\u036f]/g, '').toLowerCase();
  const q = normalizar(pregunta);
  const palabras = q.split(/[^a-z0-9]+/).filter((w) => w.length >= 3);
  const bebidas = /refresc|bebid|sed|tomar|hidrat|liquid|frio|calor|jugo|agua|soda|gaseosa/;
  const desayuno = /desayun|cereal|manana/;
  const botanas = /botana|snack|antoj|picar/;
  const listaParaGroq = productos
    .map((p, indice) => {
      const texto = normalizar([p.name, p.brand, p.categoria, p.description].join(' '));
      let puntos = palabras.reduce((n, w) => n + (texto.includes(w) ? 5 : 0), 0);
      if (bebidas.test(q) && /bebida|refresco|agua|jugo|te|soda|isoton|hidrat/.test(texto)) puntos += 15;
      if (desayuno.test(q) && /pan|leche|huevo|cereal|avena|cafe|yogur/.test(texto)) puntos += 10;
      if (botanas.test(q) && /botana|papa|galleta|cacahuate|chocolate/.test(texto)) puntos += 10;
      if (Number(p.stock) <= 0) puntos -= 8;
      return { p, puntos, indice };
    })
    .sort((a, b) => b.puntos - a.puntos || a.indice - b.indice)
    .slice(0, 40)
    .map((x) => x.p);

  console.log(`[Groq] Consulta: ${JSON.stringify(pregunta)}; candidatos: ${listaParaGroq.length}/${productos.length}`);
'''
s2 = s.replace(needle, helper + '\n  const catalogo = listaParaGroq.map((p) => ({', 1)
s2 = s2.replace('max_completion_tokens: 1200,', 'max_completion_tokens: 1800,', 1)
# No change unrelated code. Ensure targeted replacement.
backup = file.with_suffix(file.suffix + '.bak_' + datetime.now().strftime('%Y%m%d_%H%M%S'))
shutil.copy2(file, backup)
file.write_text(s2, encoding='utf-8')
try:
    completed = subprocess.run(['node', '--check', str(file)], capture_output=True, text=True)
except FileNotFoundError:
    print('Archivo actualizado. Node.js no esta disponible para validar aqui.')
    sys.exit(0)
if completed.returncode:
    shutil.copy2(backup, file)
    print('ERROR de sintaxis. Archivo original restaurado.'); print(completed.stderr)
    sys.exit(1)
print('CORRECCION GROQ APLICADA:', file)
print('Respaldo:', backup)
print('Sintaxis JavaScript: OK')
