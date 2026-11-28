import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Widget oficial de generación de códigos QR de vinculación DentiScan.
/// Cumple con la especificación ISO/IEC 18004, garantizando decodificación
/// fiable y de alto contraste mediante OpenCV, ZBar, ZXing y cámaras de dispositivos móviles.
class QrCodeWidget extends StatelessWidget {
  final String data;
  final double size;

  const QrCodeWidget({
    super.key,
    required this.data,
    this.size = 200,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Center(
        child: QrImageView(
          data: data,
          version: QrVersions.auto,
          size: size - 28,
          backgroundColor: Colors.white,
          errorCorrectionLevel: QrErrorCorrectLevel.M,
          eyeStyle: const QrEyeStyle(
            eyeShape: QrEyeShape.square,
            color: Color(0xFF0F172A),
          ),
          dataModuleStyle: const QrDataModuleStyle(
            dataModuleShape: QrDataModuleShape.square,
            color: Color(0xFF0F172A),
          ),
          padding: const EdgeInsets.all(4),
        ),
      ),
    );
  }
}
