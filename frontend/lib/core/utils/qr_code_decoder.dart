import 'dart:convert';
import 'package:dio/dio.dart';

/// Resultado del análisis y decodificación de un código QR o texto de invitación.
class QrDecodeResult {
  final bool isValid;
  final String? code;
  final String? errorMessage;
  final String rawData;

  const QrDecodeResult({
    required this.isValid,
    this.code,
    this.errorMessage,
    required this.rawData,
  });

  @override
  String toString() =>
      'QrDecodeResult(isValid: $isValid, code: $code, error: $errorMessage)';
}

/// Clasificación contextual de errores de validación de códigos de vinculación.
class CodeValidationError {
  final String title;
  final String reason;

  const CodeValidationError({
    required this.title,
    required this.reason,
  });
}

/// Decodificador oficial de códigos QR de DentiScan.
///
/// Soporta los formatos emitidos por O-090 y O-153:
/// 1. Objeto JSON emitido para códigos permanentes / compartidos:
///    {"clinic_id": "...", "clinic_name": "...", "code": "CLNICADE-08872", "type": "SHARED", "max_uses": 20}
/// 2. Texto plano del código individual (ej. "INV-37BC0BE7").
/// 3. Esquemas Deep Link ("dentiscan://invite/{code}" o "https://.../invite/{code}").
/// 4. Prefijos propietarios ("DENTISCAN:{code}").
class QrCodeDecoder {
  // Expresión regular estricta para validar códigos alfanuméricos de clínica o invitación
  static final RegExp _validCodePattern = RegExp(r'^[A-Z0-9\-]{4,36}$');

  /// Decodifica de forma segura la cadena capturada por la cámara o visor.
  static QrDecodeResult decode(String? rawInput) {
    if (rawInput == null || rawInput.trim().isEmpty) {
      return const QrDecodeResult(
        isValid: false,
        errorMessage: 'El código QR está vacío o no pudo ser leído.',
        rawData: '',
      );
    }

    final cleaned = rawInput.trim();

    // -------------------------------------------------------------------------
    // CASO 1: OBJETO JSON (Código Permanente O-090 / SHARED)
    // -------------------------------------------------------------------------
    if (cleaned.startsWith('{') ||
        cleaned.endsWith('}') ||
        cleaned.contains('{"') ||
        cleaned.contains('":')) {
      try {
        final startIdx = cleaned.indexOf('{');
        final endIdx = cleaned.lastIndexOf('}');
        if (startIdx == -1 || endIdx == -1 || endIdx <= startIdx) {
          return QrDecodeResult(
            isValid: false,
            errorMessage: 'Código QR con formato JSON malformado o incompleto.',
            rawData: cleaned,
          );
        }
        final jsonStr = cleaned.substring(startIdx, endIdx + 1);
        final dynamic decoded = jsonDecode(jsonStr);
        if (decoded is Map<String, dynamic>) {
          // Buscar el código en claves posibles con insensibilidad a mayúsculas
          String? extractedCode;
          for (final key in [
            'code',
            'CODE',
            'invitation_code',
            'invitationCode',
            'qr_code',
            'qrCode',
            'Code'
          ]) {
            if (decoded.containsKey(key) && decoded[key] != null) {
              final val = decoded[key].toString().trim();
              if (val.isNotEmpty) {
                extractedCode = val;
                break;
              }
            }
          }

          if (extractedCode != null && extractedCode.isNotEmpty) {
            final upperCode = extractedCode.toUpperCase();
            if (_validCodePattern.hasMatch(upperCode)) {
              return QrDecodeResult(
                isValid: true,
                code: upperCode,
                rawData: cleaned,
              );
            } else {
              return QrDecodeResult(
                isValid: false,
                errorMessage: 'El identificador en el QR tiene un formato no válido: $extractedCode',
                rawData: cleaned,
              );
            }
          } else {
            return QrDecodeResult(
              isValid: false,
              errorMessage: 'El objeto QR no contiene un campo de código de vinculación válido.',
              rawData: cleaned,
            );
          }
        }
      } catch (e) {
        return QrDecodeResult(
          isValid: false,
          errorMessage: 'El código QR contiene un formato JSON malformado o corrupto.',
          rawData: cleaned,
        );
      }
    }

    // -------------------------------------------------------------------------
    // CASO 2: DEEP LINKS (dentiscan://invite/{code} o con parámetros)
    // -------------------------------------------------------------------------
    if (cleaned.contains('code=')) {
      final uri = Uri.tryParse(cleaned);
      if (uri != null && uri.queryParameters.containsKey('code')) {
        final codeParam = uri.queryParameters['code']!.trim().toUpperCase();
        if (_validCodePattern.hasMatch(codeParam)) {
          return QrDecodeResult(
            isValid: true,
            code: codeParam,
            rawData: cleaned,
          );
        }
      }
    }

    if (cleaned.contains('dentiscan://invite/')) {
      final afterScheme = cleaned.split('dentiscan://invite/').last.split('?').first.trim().toUpperCase();
      if (_validCodePattern.hasMatch(afterScheme)) {
        return QrDecodeResult(
          isValid: true,
          code: afterScheme,
          rawData: cleaned,
        );
      }
    }

    if (cleaned.contains('/invite/')) {
      final parts = cleaned.split('/invite/');
      if (parts.length > 1 && parts[1].isNotEmpty) {
        final codeCandidate = parts[1].split('?').first.split('/')[0].trim().toUpperCase();
        if (_validCodePattern.hasMatch(codeCandidate)) {
          return QrDecodeResult(
            isValid: true,
            code: codeCandidate,
            rawData: cleaned,
          );
        }
      }
    }

    // -------------------------------------------------------------------------
    // CASO 3: PREFIJOS PROPIETARIOS (DENTISCAN:{code})
    // -------------------------------------------------------------------------
    var candidate = cleaned;
    if (candidate.toUpperCase().startsWith('DENTISCAN:')) {
      candidate = candidate.substring(10).trim();
    }

    // -------------------------------------------------------------------------
    // CASO 4: TEXTO PLANO ALFANUMÉRICO DIRECTO (INV-37BC0BE7, CLNICADE-08872, etc.)
    // -------------------------------------------------------------------------
    final upperCandidate = candidate.toUpperCase();
    if (_validCodePattern.hasMatch(upperCandidate)) {
      return QrDecodeResult(
        isValid: true,
        code: upperCandidate,
        rawData: cleaned,
      );
    }

    return QrDecodeResult(
      isValid: false,
      errorMessage: 'El contenido escaneado no es un código de clínica ni de invitación válido.',
      rawData: cleaned,
    );
  }

  /// Clasifica con precisión el tipo de error devuelto por la red o backend FastAPI.
  static CodeValidationError classifyError(dynamic error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError ||
          (error.error != null && error.error.toString().contains('SocketException'))) {
        return const CodeValidationError(
          title: 'Error de conexión',
          reason: 'No se pudo conectar con el servidor de DentiScan. Verifica que el dispositivo tenga acceso de red y que el servicio backend esté en línea.',
        );
      }

      final statusCode = error.response?.statusCode;
      final detail = error.response?.data is Map
          ? (error.response!.data['detail']?.toString())
          : null;

      if (statusCode == 404) {
        return CodeValidationError(
          title: 'Código no encontrado',
          reason: detail ?? 'Este código de vinculación no existe en el registro de clínicas DentiScan.',
        );
      }

      if (statusCode == 400 || statusCode == 410) {
        return CodeValidationError(
          title: 'Invitación expirada',
          reason: detail ?? 'El código de vinculación individual ha caducado (vigencia máxima de 48 horas).',
        );
      }

      if (statusCode == 409) {
        return CodeValidationError(
          title: 'Código no disponible',
          reason: detail ?? 'Esta invitación ya fue utilizada previamente o alcanzó el límite de vinculaciones.',
        );
      }

      if (statusCode != null && statusCode >= 500) {
        return const CodeValidationError(
          title: 'Error del servidor',
          reason: 'Ocurrió un error interno en el servidor al verificar el código. Intenta nuevamente.',
        );
      }
    }

    final errStr = error.toString();
    if (errStr.contains('404')) {
      return const CodeValidationError(
        title: 'Código no encontrado',
        reason: 'Este código de vinculación no existe en el registro de clínicas DentiScan.',
      );
    }
    if (errStr.contains('400') ||
        errStr.contains('410') ||
        errStr.toLowerCase().contains('expirad') ||
        errStr.toLowerCase().contains('caducad')) {
      return const CodeValidationError(
        title: 'Invitación expirada',
        reason: 'El código de vinculación individual ha caducado (vigencia máxima de 48 horas).',
      );
    }
    if (errStr.contains('409') ||
        errStr.toLowerCase().contains('utilizad') ||
        errStr.toLowerCase().contains('límite') ||
        errStr.toLowerCase().contains('limite')) {
      return const CodeValidationError(
        title: 'Código no disponible',
        reason: 'Esta invitación ya fue utilizada previamente o alcanzó el límite de vinculaciones.',
      );
    }
    if (errStr.toLowerCase().contains('socket') ||
        errStr.toLowerCase().contains('connection') ||
        errStr.toLowerCase().contains('timeout')) {
      return const CodeValidationError(
        title: 'Error de conexión',
        reason: 'No se pudo conectar con el servidor de DentiScan. Verifica tu conexión a internet o red.',
      );
    }

    return const CodeValidationError(
      title: 'El código no es válido',
      reason: 'El código ingresado o escaneado no pudo ser verificado. Consulta con tu consultorio dental.',
    );
  }
}

