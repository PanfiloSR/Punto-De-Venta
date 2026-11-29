import 'package:flutter/material.dart';
import '../utils/texto_legible.dart';

/// Tarjeta común para tienda pública y clientes.
/// La última fila siempre contiene el precio y el carrito.
class TarjetaCatalogo extends StatelessWidget {
  final Map<String, dynamic> producto;
  final Widget imagen;
  final VoidCallback abrirDetalle;
  final VoidCallback? anadir;
  const TarjetaCatalogo({super.key, required this.producto, required this.imagen,
    required this.abrirDetalle, this.anadir});

  String dato(String campo, [String alterno = '']) {
    final t = textoLegible(producto[campo] ?? (alterno.isEmpty ? '' : producto[alterno])).trim();
    return t;
  }

  @override
  Widget build(BuildContext context) {
    final nombre = dato('name');
    final marca = dato('brand', 'marca');
    final categoria = dato('categoria', 'category');
    final precio = double.tryParse('${producto['sale_price'] ?? producto['precio_venta'] ?? 0}') ?? 0;
    final existencias = double.tryParse('${producto['stock'] ?? 0}') ?? 0;
    final disponible = producto['disponible'] == true || existencias > 0;
    return Card(
      color: const Color(0xFFE9F1FA), elevation: 0, clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: abrirDetalle,
        child: Padding(padding: const EdgeInsets.all(12), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(height: 130, width: double.infinity, child: imagen),
            const SizedBox(height: 8),
            Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Color(0xFF002254))),
            const SizedBox(height: 3),
            Text('Marca: ${marca.isEmpty ? 'Sin marca' : marca}', maxLines: 1,
              overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            Text('Categoría: ${categoria.isEmpty ? 'Sin categoría' : categoria}', maxLines: 1,
              overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Text(disponible ? 'Disponible' : 'Agotado',
              style: TextStyle(fontSize: 11, color: disponible ? Colors.green.shade800 : Colors.red.shade800)),
            const Spacer(),
            Row(children: [
              Expanded(child: Text('\$${precio.toStringAsFixed(2)}', maxLines: 1,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Color(0xFF002254)))),
              IconButton.filledTonal(tooltip: disponible ? 'Añadir producto' : 'Sin existencias',
                onPressed: disponible ? anadir : null,
                icon: const Icon(Icons.add_shopping_cart_outlined)),
            ]),
          ],
        )),
      ),
    );
  }
}
