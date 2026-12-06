import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_app/utils/producto_identidad.dart';

void main() {
  test('Conserva identificadores distintos de PostgreSQL', () {
    expect(productoId({'_id': 'pg:16'}), 'pg:16');
    expect(productoId({'id': 'pg:205'}), 'pg:205');
  });
  test('SQLite restaura identidad y booleanos sin colisiones', () {
    final a = normalizarProducto({'remote_id': 'pg:16', 'is_fractional': 0});
    final b = normalizarProducto({'remote_id': 'pg:205', 'is_fractional': 1});
    expect(a?['_id'], 'pg:16');
    expect(b?['_id'], 'pg:205');
    expect(a?['id'], isNot(b?['id']));
    expect(a?['is_fractional'], false);
    expect(b?['is_fractional'], true);
  });
  test('Nunca usa null como identificador', () {
    expect(normalizarProducto({'_id': 'null'}), isNull);
    expect(productoId({'_id': null, 'remote_id': 'pg:2'}), 'pg:2');
    expect(productoId({'_id': '', 'id': 'pg:3'}), 'pg:3');
  });
}
