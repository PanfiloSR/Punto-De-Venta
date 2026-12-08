'use strict';
// Páginas HTML mínimas del pago. Sin dependencias: se pueden probar sin Express.

// Página que monta Stripe Embedded Checkout. Flutter la muestra dentro de un diálogo (WebView/iframe).
// El client_secret llega en el "hash" de la URL (#cs_test_...), que el navegador NO envía al servidor.
function embebida(clavePublica) {
  const pk = /^pk_test_[A-Za-z0-9]+$/.test(String(clavePublica || '')) ? clavePublica : ''; // solo claves de prueba
  return `<!doctype html>
<html lang="es"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Pago</title>
<style>body{margin:0;font-family:Arial,sans-serif;background:#fff}#msg{padding:28px;text-align:center;color:#444}</style>
</head><body>
<div id="msg">Cargando el pago...</div>
<div id="checkout"></div>
<script src="https://js.stripe.com/v3/"></script>
<script>
(async function () {
  var pk = "${pk}";
  var cs = decodeURIComponent(location.hash.slice(1));
  var msg = document.getElementById('msg');
  if (!pk) { msg.textContent = 'Falta configurar la clave pública de Stripe en el servidor.'; return; }
  // Solo sesiones de PRUEBA. No se limita el resto de caracteres: el secreto de Stripe puede traer "#", "%", "-", etc.
  if (cs.indexOf('cs_test_') !== 0 || cs.length > 2000) { msg.textContent = 'No se pudo iniciar el pago (código recibido: ' + cs.length + ' caracteres).'; return; }
  try {
    var stripe = Stripe(pk);
    var checkout = await stripe.initEmbeddedCheckout({ fetchClientSecret: async function () { return cs; } });
    msg.remove();
    checkout.mount('#checkout');
  } catch (e) { msg.textContent = 'No se pudo cargar el formulario de pago.'; }
})();
</script>
</body></html>`;
}

// Páginas a las que Stripe regresa al cliente (sin datos).
function pagina(titulo, texto) {
  return `<!doctype html><html lang="es"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>${titulo}</title>
<body style="font-family:sans-serif;text-align:center;padding:48px"><h2>${titulo}</h2><p>${texto}</p></body></html>`;
}

module.exports = { embebida, pagina };
