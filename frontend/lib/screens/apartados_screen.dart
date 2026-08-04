import 'package:flutter/material.dart';

class ApartadosScreen extends StatelessWidget {
  const ApartadosScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Apartados y Fiados')),
      body: const Center(child: Text('Vista: Apartados y Fiados', style: TextStyle(fontSize: 20))),
    );
  }
}