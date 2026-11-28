import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/utils/qr_code_decoder.dart';
import 'package:frontend/features/registration_patient/data/patient_registration_repository.dart';

/// P-003: Lectura de código QR (Figma 1984:2547)
/// Visor oficial con cámara real mediante mobile_scanner, escaneo desde imagen,
/// linterna, extracción de formato dentiscan://invite/{code} y validación contra backend.
class P003QrScannerScreen extends StatefulWidget {
  final PatientRegistrationRepository? repository;
  final TokenStorage? tokenStorage;
  final MobileScannerController? controller;
  final bool enableLiveCamera;

  const P003QrScannerScreen({
    super.key,
    this.repository,
    this.tokenStorage,
    this.controller,
    this.enableLiveCamera = true,
  });

  @override
  State<P003QrScannerScreen> createState() => _P003QrScannerScreenState();
}

class _P003QrScannerScreenState extends State<P003QrScannerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late AnimationController _animController;
  late Animation<double> _scanAnimation;
  late final PatientRegistrationRepository _repository;
  late final TokenStorage _tokenStorage;
  late final MobileScannerController _scannerController;
  late final bool _ownsController;

  bool _isTorchOn = false;
  bool _isProcessing = false;
  final TextEditingController _simCodeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repository = widget.repository ?? PatientRegistrationRepository();
    _tokenStorage = widget.tokenStorage ?? TokenStorage();

    _ownsController = widget.controller == null;
    _scannerController = widget.controller ??
        MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
          facing: CameraFacing.back,
          torchEnabled: false,
          autoStart: widget.enableLiveCamera,
        );

    _animController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _scanAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_scannerController.value.hasCameraPermission) return;
    if (state == AppLifecycleState.resumed) {
      if (widget.enableLiveCamera) {
        _scannerController.start().catchError((e) {
          debugPrint('Error resuming scanner: $e');
        });
      }
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _scannerController.stop().catchError((e) {
        debugPrint('Error pausing scanner: $e');
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animController.dispose();
    _simCodeController.dispose();
    if (_ownsController) {
      _scannerController.dispose();
    }
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    try {
      await _scannerController.toggleTorch();
      setState(() {
        _isTorchOn = !_isTorchOn;
      });
    } catch (e) {
      debugPrint('Error toggling torch: $e');
    }
  }

  Future<void> _scanFromImage() async {
    if (_isProcessing) return;
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;

      setState(() {
        _isProcessing = true;
      });

      final capture = await _scannerController.analyzeImage(image.path);
      if (capture != null && capture.barcodes.isNotEmpty) {
        final raw = capture.barcodes.first.rawValue ?? capture.barcodes.first.displayValue;
        if (raw != null && raw.isNotEmpty) {
          await _processScannedCode(raw);
          return;
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se detectó ningún código QR legible en la imagen seleccionada.'),
            backgroundColor: AppColors.errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al analizar la imagen: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _processScannedCode(String rawCode) async {
    if (_isProcessing) return;

    final decodeResult = QrCodeDecoder.decode(rawCode);
    if (!decodeResult.isValid || decodeResult.code == null) {
      if (!mounted) return;
      context.push('/patient/error/invalid-code', extra: {
        'code': 'CÓDIGO NO RECONOCIDO',
        'title': 'Código no reconocido',
        'reason': decodeResult.errorMessage ??
            'El código QR escaneado no contiene un formato de vinculación válido.',
      });
      return;
    }

    final code = decodeResult.code!;

    setState(() {
      _isProcessing = true;
    });

    try {
      final res = await _repository.validateInvitationCode(code);
      if (!mounted) return;

      final clinicId = res['clinic_id']?.toString() ?? '';
      final clinicName = res['clinic_name']?.toString() ?? 'Clínica Odontológica';
      final codeType = res['code_type']?.toString() ?? 'SHARED';

      final token = await _tokenStorage.getAccessToken();
      final role = await _tokenStorage.getUserRole();
      if (!mounted) return;

      if (token != null && role == 'PATIENT') {
        // Paciente autenticado: confirmar antes de vincular
        final confirmed = await _showLinkConfirmationDialog(clinicName, code);
        if (confirmed == true && mounted) {
          await ApiClient().dio.post(
            '/api/v1/patients/me/link-invitation',
            data: {'code': code.trim().toUpperCase()},
          );
          if (!mounted) return;
          context.push('/patient/linking-success', extra: {
            'clinicId': clinicId,
            'clinicName': clinicName,
            'invitationCode': code,
            'codeType': codeType,
          });
        }
      } else {
        // Paciente invitado: Redirigir a confirmación visual de clínica (Figma P-057 Pre-Registro)
        final clinicCity = res['clinic_city']?.toString() ?? res['clinic_address']?.toString() ?? 'Huánuco, Perú';
        context.push('/patient/clinic-confirmation', extra: {
          'clinicId': clinicId,
          'clinicName': clinicName,
          'clinicCity': clinicCity,
          'invitationCode': code,
          'codeType': codeType,
          'isPreRegistration': true,
        });
      }
    } catch (e) {
      if (!mounted) return;
      final classified = QrCodeDecoder.classifyError(e);
      context.push('/patient/error/invalid-code', extra: {
        'code': code,
        'title': classified.title,
        'reason': classified.reason,
      });
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<bool?> _showLinkConfirmationDialog(String clinicName, String code) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Confirmar Vinculación', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Se ha reconocido el código QR de:'),
            const SizedBox(height: 8),
            Text(
              clinicName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.patientBluePrimary),
            ),
            const SizedBox(height: 12),
            const Text(
              'Al confirmar, tu expediente y consultas quedarán vinculados a este consultorio dental para brindarte atención personalizada.',
              style: TextStyle(fontSize: 13, height: 1.3),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            key: const Key('p003_confirm_link_dialog_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.patientBluePrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar Vinculación'),
          ),
        ],
      ),
    );
  }

  void _showSimulatorDialog() {
    _simCodeController.text = 'CLNICADE-08872';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Simulador de lectura QR'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Ingresa o confirma el código para simular la detección visual de la cámara:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _simCodeController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Código simulado',
              ),
              textCapitalization: TextCapitalization.characters,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            key: const Key('p003_simulate_scan_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.patientBluePrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              _processScannedCode(_simCodeController.text);
            },
            child: const Text('Simular Escaneo'),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraPreview() {
    if (!widget.enableLiveCamera) {
      return _buildFallbackViewfinder();
    }

    return MobileScanner(
      controller: _scannerController,
      fit: BoxFit.cover,
      onDetect: (BarcodeCapture capture) {
        if (_isProcessing) return;
        for (final barcode in capture.barcodes) {
          final val = barcode.rawValue ?? barcode.displayValue;
          if (val != null && val.isNotEmpty) {
            _processScannedCode(val);
            break;
          }
        }
      },
      errorBuilder: (context, error) {
        return _buildCameraErrorView(error.toString());
      },
      placeholderBuilder: (context) {
        return Container(
          color: const Color(0xFF0F172A),
          child: const Center(
            child: CircularProgressIndicator(color: AppColors.patientBluePrimary),
          ),
        );
      },
    );
  }

  Widget _buildFallbackViewfinder() {
    return Container(
      color: const Color(0xFF0F172A),
      child: Opacity(
        opacity: 0.15,
        child: GridPaper(
          color: Colors.cyanAccent,
          divisions: 2,
          subdivisions: 1,
        ),
      ),
    );
  }

  Widget _buildCameraErrorView(String err) {
    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(horizontal: 24.0),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off_outlined, color: Colors.amber, size: 54),
            const SizedBox(height: 16),
            const Text(
              'Cámara no disponible',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'No se pudo acceder a la cámara en este dispositivo ($err).\nPuedes seleccionar una captura de QR desde la galería o ingresar el código.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () => context.push('/patient/camera-permission', extra: {'mode': 'qr'}),
              icon: const Icon(Icons.lock_open, size: 18),
              label: const Text('Revisar Permisos'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Previsualización de cámara real o visor de respaldo
          Positioned.fill(
            child: _buildCameraPreview(),
          ),

          // Central QR Overlay & Viewfinder
          SafeArea(
            child: Column(
              children: [
                // Top Action Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        key: const Key('p003_back_button'),
                        icon: const Icon(Icons.close, color: Colors.white, size: 28),
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/patient/clinic-code');
                          }
                        },
                      ),
                      Column(
                        children: const [
                          Text(
                            'DentiScan AI',
                            style: TextStyle(
                              color: AppColors.patientBluePrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Escanear código QR',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        key: const Key('p003_torch_toggle'),
                        icon: Icon(
                          _isTorchOn ? Icons.flash_on : Icons.flash_off,
                          color: _isTorchOn ? Colors.amber : Colors.white70,
                          size: 26,
                        ),
                        onPressed: _toggleTorch,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32.0),
                  child: Text(
                    'Escanea el QR de tu clínica\nMantén el móvil estable y dentro del marco para escanear el código QR de tu consultorio.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),

                const Spacer(),

                // Central Focus Viewfinder
                Center(
                  child: Container(
                    width: 270,
                    height: 270,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: AppColors.patientBluePrimary.withValues(alpha: 0.6),
                        width: 2,
                      ),
                    ),
                    child: Stack(
                      children: [
                        // 4 Framing Corner Accents
                        const Positioned(
                          top: 10,
                          left: 10,
                          child: _CornerAccent(isTop: true, isLeft: true),
                        ),
                        const Positioned(
                          top: 10,
                          right: 10,
                          child: _CornerAccent(isTop: true, isLeft: false),
                        ),
                        const Positioned(
                          bottom: 10,
                          left: 10,
                          child: _CornerAccent(isTop: false, isLeft: true),
                        ),
                        const Positioned(
                          bottom: 10,
                          right: 10,
                          child: _CornerAccent(isTop: false, isLeft: false),
                        ),

                        // Animated scanning line
                        AnimatedBuilder(
                          animation: _scanAnimation,
                          builder: (context, child) {
                            return Positioned(
                              top: 24 + (_scanAnimation.value * 210),
                              left: 20,
                              right: 20,
                              child: Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  color: AppColors.patientBluePrimary,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.patientBluePrimary.withValues(alpha: 0.8),
                                      blurRadius: 8,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            );
                          },
                        ),

                        // Subtitle status inside frame
                        Positioned(
                          bottom: 14,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _isProcessing ? 'Validando código QR...' : 'Buscando código QR...',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),

                        if (_isProcessing)
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.patientBluePrimary),
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'Verificando clínica...',
                                    style: TextStyle(color: Colors.white, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // Bottom Action buttons
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
                  child: Column(
                    children: [
                      // Acción secundaria: Escanear desde imagen (Galería / WhatsApp)
                      ElevatedButton.icon(
                        key: const Key('p003_scan_from_image_button'),
                        onPressed: _scanFromImage,
                        icon: const Icon(Icons.image_outlined, size: 20),
                        label: const Text('Escanear desde imagen'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.patientBluePrimary,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Manual code alternative
                      OutlinedButton.icon(
                        key: const Key('p003_manual_code_button'),
                        onPressed: () => context.push('/patient/clinic-code'),
                        icon: const Icon(Icons.dialpad, size: 20),
                        label: const Text('Ingresar código manualmente'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Simulator trigger for E2E / widget tests
                      TextButton.icon(
                        key: const Key('p003_simulator_trigger'),
                        onPressed: _showSimulatorDialog,
                        icon: const Icon(Icons.qr_code_2, color: AppColors.patientBluePrimary, size: 18),
                        label: const Text(
                          'Probar con QR de prueba (Simulador)',
                          style: TextStyle(color: AppColors.patientBluePrimary, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerAccent extends StatelessWidget {
  final bool isTop;
  final bool isLeft;

  const _CornerAccent({required this.isTop, required this.isLeft});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        border: Border(
          top: isTop
              ? const BorderSide(color: AppColors.patientBluePrimary, width: 4)
              : BorderSide.none,
          bottom: !isTop
              ? const BorderSide(color: AppColors.patientBluePrimary, width: 4)
              : BorderSide.none,
          left: isLeft
              ? const BorderSide(color: AppColors.patientBluePrimary, width: 4)
              : BorderSide.none,
          right: !isLeft
              ? const BorderSide(color: AppColors.patientBluePrimary, width: 4)
              : BorderSide.none,
        ),
      ),
    );
  }
}
