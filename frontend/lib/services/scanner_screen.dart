import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() {
    return _ScannerScreenState();
  }
}

class _ScannerScreenState extends State<ScannerScreen> {
  static const Color headingColor = Color(0xFF002254);
  static const Color buttonColor = Color(0xFF00C0FF);
  static const Color backgroundColor = Colors.white;

  // Se amplían los formatos para aceptar alfanuméricos (Code 128, Code 39, Code 93, QR, etc.) y longitudes variables (como 10 dígitos)
  final MobileScannerController _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.upcA,
      BarcodeFormat.code128, // Soporta números, letras y longitudes variables
      BarcodeFormat.code39,  // Soporta alfanumérico
      BarcodeFormat.code93,
      BarcodeFormat.qrCode,  // Opcional, para códigos QR
      BarcodeFormat.itf,
    ],
  );

  // Antirebote para evitar dobles lecturas.
  bool _hasScanned = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        foregroundColor: headingColor,
        surfaceTintColor: backgroundColor,
        elevation: 0,
        title: const Text(
          'Escanear Código',
          style: TextStyle(
            color: headingColor,
            fontWeight: FontWeight.w900,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.flash_on_rounded,
              color: headingColor,
            ),
            tooltip: 'Activar o desactivar flash',
            onPressed: () {
              _controller.toggleTorch();
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (BarcodeCapture capture) {
              if (_hasScanned) {
                return;
              }

              final List<Barcode> barcodes = capture.barcodes;

              for (final Barcode barcode in barcodes) {
                if (barcode.rawValue != null) {
                  setState(() {
                    _hasScanned = true;
                  });

                  Navigator.pop(
                    context,
                    barcode.rawValue,
                  );
                  break;
                }
              }
            },
          ),
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.20),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                24,
                26,
                24,
                28,
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: headingColor.withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.qr_code_scanner_rounded,
                          color: Colors.white,
                          size: 21,
                        ),
                        SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            'Coloca el código dentro del recuadro',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(
                      maxWidth: 330,
                      maxHeight: 220,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: buttonColor,
                        width: 4,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: buttonColor.withValues(alpha: 0.25),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 18,
                          right: 18,
                          top: 106,
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: buttonColor,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: [
                                BoxShadow(
                                  color: buttonColor.withValues(alpha: 0.65),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 17,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: const Text(
                      'Formatos admitidos: Todos (EAN, Code 128, Code 39, QR)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: headingColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}