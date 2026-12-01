const test = require('node:test');
const assert = require('node:assert/strict');
const { prepararItems, validarTipo } = require('../services/validarVenta');
const id = '507f1f77bcf86cd799439011';
test('rechaza venta vacía', () => assert.throws(() => prepararItems([]), /entre 1 y 100/));
test('rechaza producto duplicado', () => assert.throws(() => prepararItems([{product_id:id,quantity:1},{product_id:id,quantity:1}]), /dos veces/));
test('rechaza cantidad negativa', () => assert.throws(() => prepararItems([{product_id:id,quantity:-2}]), /positivo/));
test('acepta cantidades con hasta 3 decimales', () => assert.equal(prepararItems([{product_id:id,quantity:1.125}])[0].quantity,1.125));
test('rechaza tipo de pago desconocido', () => assert.throws(() => validarTipo('Bitcoin','Pagado'), /pago/));
