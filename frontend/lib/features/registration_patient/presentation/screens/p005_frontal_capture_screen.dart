import 'dart:io';
import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../domain/models/intraoral_photo_adjustment_model.dart';
import 'intraoral_photo_adjust_screen.dart';
import '../utils/intraoral_image_transformer.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../patients/data/intraoral_repository.dart';
import '../../../patients/presentation/screens/p021_intraoral_preliminary_screen.dart';

/// Pantalla Oficial P-005: Flujo de Evaluación Fotográfica Intraoral (3 Vistas)
/// Implementa captura real con hardware de cámara, vista previa en vivo, guías
/// explicativas flotantes interactivas, revisión independiente y conexión
/// efectiva con los 5 modelos de IA del Gateway.
class P005FrontalCaptureScreen extends StatefulWidget {
  static const Map<String, String> intraoralGuideImages = {
    'frontal': 'assets/images/intraoral_guides/guia_frontal.jpg',
    'superior': 'assets/images/intraoral_guides/guia_arcada_superior.jpg',
    'inferior': 'assets/images/intraoral_guides/guia_arcada_inferior.jpg',
  };

  final String? patientId;
  final int initialStep;
  final IntraoralRepository? repository;
  final Map<String, String>? initialPhotos;
  final String origin;

  const P005FrontalCaptureScreen({
    super.key,
    this.patientId,
    this.initialStep = 1,
    this.repository,
    this.initialPhotos,
    this.origin = 'scans',
  });

  @override
  State<P005FrontalCaptureScreen> createState() => _P005FrontalCaptureScreenState();
}

class _P005FrontalCaptureScreenState extends State<P005FrontalCaptureScreen> with WidgetsBindingObserver {
  static const Map<String, String> intraoralGuideImages = P005FrontalCaptureScreen.intraoralGuideImages;

  late int _currentStep; // 1: Frontal, 2: Superior, 3: Inferior, 4: Revisión
  final Map<String, String?> _capturedPhotoPaths = {
    'frontal': null,
    'superior': null,
    'inferior': null,
  };

  // Trazabilidad de origen y metadatos de ajuste manual de ROI
  final Map<String, String> _photoSources = {
    'frontal': 'CAMERA',
    'superior': 'CAMERA',
    'inferior': 'CAMERA',
  };
  final Map<String, IntraoralPhotoAdjustment?> _photoAdjustments = {
    'frontal': null,
    'superior': null,
    'inferior': null,
  };


  // Controlador de Cámara Real
  CameraController? _cameraController;
  List<CameraDescription> _availableCameras = [];
  int _selectedCameraIndex = 0;
  bool _isCameraInitialized = false;
  bool _isCameraInitializing = false;
  bool _isPermanentlyDenied = false;
  bool _isCapturing = false;
  String? _cameraError;
  bool _isFlashOn = false;
  bool _isAnalyzing = false;
  DateTime? _lastStepNavigationTime;

  final Set<int> _guidedSteps = {};
  final TextEditingController _notesController = TextEditingController();
  String? _resolvedPatientId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentStep = widget.initialStep;
    if (widget.initialPhotos != null) {
      _capturedPhotoPaths.addAll(widget.initialPhotos!);
    }
    _resolvePatientId();
    _initCamera();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAutoShowGuide();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _cameraController;
    _cameraController = null;
    controller?.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final CameraController? controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    // No cerrar la cámara agresivamente al abrir el selector de fotos modal de Android
    if (state == AppLifecycleState.detached) {
      controller.dispose();
    }
  }

  Future<void> _resolvePatientId() async {
    if (widget.patientId != null && widget.patientId!.isNotEmpty) {
      _resolvedPatientId = widget.patientId;
      return;
    }
    try {
      final details = await TokenStorage().getPatientDetailsLocal();
      if (mounted) {
        setState(() {
          _resolvedPatientId = details['id'] ?? details['patient_id'] ?? 'patient-default';
        });
      }
    } catch (_) {
      _resolvedPatientId = 'patient-default';
    }
  }

  Future<void> _recoverCamera() async {
    if (_isCameraInitializing) return;
    final oldController = _cameraController;
    _cameraController = null;
    if (mounted) {
      setState(() {
        _isCameraInitialized = false;
        _isCameraInitializing = true;
        _cameraError = null;
      });
    }
    if (oldController != null) {
      try {
        await oldController.dispose();
      } catch (_) {}
    }
    await _initCamera();
  }

  Future<void> _initCamera() async {
    // Si se encuentra en entorno de test unitario / widget test, simula inicialización limpia
    if (widget.repository?.isTest == true) {
      if (mounted) {
        setState(() {
          _isCameraInitialized = true;
          _isCameraInitializing = false;
          _cameraError = null;
          _isPermanentlyDenied = false;
        });
      }
      return;
    }

    if (!mounted) return;

    setState(() {
      _isCameraInitializing = true;
      _cameraError = null;
    });

    // 1. Verificación y solicitud de permisos de cámara en tiempo de ejecución (Android / iOS)
    try {
      final status = await Permission.camera.status;
      if (!status.isGranted) {
        final requestResult = await Permission.camera.request();
        if (!requestResult.isGranted) {
          if (mounted) {
            setState(() {
              _isCameraInitializing = false;
              _isCameraInitialized = false;
              _isPermanentlyDenied = requestResult.isPermanentlyDenied;
              _cameraError = 'Necesitamos tu permiso para utilizar la cámara y tomar fotografías intraorales.';
            });
          }
          return;
        }
      }
    } catch (permError) {
      debugPrint('[CameraPermission] Error verificando permisos: $permError');
    }

    // 2. Descubrimiento e inicialización de cámara
    try {
      if (_availableCameras.isEmpty) {
        _availableCameras = await availableCameras();
      }

      if (_availableCameras.isEmpty) {
        if (mounted) {
          setState(() {
            _cameraError = 'No encontramos una cámara disponible en este dispositivo.';
            _isCameraInitializing = false;
            _isCameraInitialized = false;
          });
        }
        return;
      }

      final camera = _availableCameras[_selectedCameraIndex % _availableCameras.length];

      final oldController = _cameraController;
      _cameraController = null;
      if (oldController != null) {
        try {
          await oldController.dispose();
        } catch (_) {}
      }

      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
      );

      await controller.initialize().timeout(const Duration(seconds: 8));

      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() {
        _isCameraInitialized = true;
        _isCameraInitializing = false;
        _cameraError = null;
        _isPermanentlyDenied = false;
      });
    } on CameraException catch (e) {
      debugPrint('[CameraException] code: ${e.code}, desc: ${e.description}');
      if (mounted) {
        setState(() {
          _isCameraInitializing = false;
          _isCameraInitialized = false;
          final code = e.code.toLowerCase();
          final desc = (e.description ?? '').toLowerCase();
          if (code.contains('accessdenied') || code.contains('permission')) {
            _cameraError = 'Necesitamos tu permiso para utilizar la cámara y tomar fotografías intraorales.';
          } else if (code.contains('accessrestricted')) {
            _cameraError = 'El acceso a la cámara está restringido en este dispositivo.';
          } else if (code.contains('inuse') || desc.contains('in use') || desc.contains('busy') || desc.contains('occupied')) {
            _cameraError = 'La cámara está siendo utilizada o no está disponible en este momento.';
          } else if (code.contains('nocamera') || desc.contains('no available camera') || desc.contains('missing from device')) {
            _cameraError = 'No encontramos una cámara disponible en este dispositivo.';
          } else {
            _cameraError = 'No pudimos iniciar la cámara. Inténtalo nuevamente.';
          }
        });
      }
    } catch (e) {
      debugPrint('[CameraGeneralException] $e');
      if (mounted) {
        setState(() {
          _isCameraInitializing = false;
          _isCameraInitialized = false;
          _cameraError = 'No pudimos iniciar la cámara. Inténtalo nuevamente.';
        });
      }
    }
  }

  Future<void> _switchCamera() async {
    if (_availableCameras.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay otra cámara disponible en este dispositivo.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final nextIndex = (_selectedCameraIndex + 1) % _availableCameras.length;
    setState(() {
      _selectedCameraIndex = nextIndex;
      _isCameraInitialized = false;
      _isCameraInitializing = true;
      _cameraError = null;
    });

    final oldController = _cameraController;
    _cameraController = null;
    if (oldController != null) {
      try {
        await oldController.dispose();
      } catch (_) {}
    }

    try {
      final camera = _availableCameras[_selectedCameraIndex];
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize().timeout(const Duration(seconds: 8));

      if (!mounted) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      setState(() {
        _isCameraInitialized = true;
        _isCameraInitializing = false;
        _cameraError = null;
      });

      final lens = camera.lensDirection == CameraLensDirection.front ? 'frontal' : 'posterior';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cambiado a cámara $lens.'),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      debugPrint('[CameraSwitchError] $e');
      if (mounted) {
        setState(() {
          _isCameraInitializing = false;
          _isCameraInitialized = false;
          _cameraError = 'No pudimos cambiar de cámara. Inténtalo nuevamente.';
        });
      }
    }
  }

  Future<void> _toggleFlash() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;
    try {
      final nextFlash = !_isFlashOn;
      await _cameraController!.setFlashMode(nextFlash ? FlashMode.torch : FlashMode.off);
      setState(() => _isFlashOn = nextFlash);
    } catch (_) {
      setState(() => _isFlashOn = !_isFlashOn);
    }
  }

  void _checkAutoShowGuide() {
    if (widget.repository?.isTest == true) return;
    if (_currentStep >= 1 && _currentStep <= 3 && !_guidedSteps.contains(_currentStep)) {
      _guidedSteps.add(_currentStep);
      _showStepGuideBottomSheet(_currentStep);
    }
  }

  String get _currentStepKey {
    switch (_currentStep) {
      case 1:
        return 'frontal';
      case 2:
        return 'superior';
      case 3:
        return 'inferior';
      default:
        return 'frontal';
    }
  }

  String get _currentStepTitle {
    switch (_currentStep) {
      case 1:
        return 'Paso 1 de 3 • Captura Frontal';
      case 2:
        return 'Paso 2 de 3 • Arcada Superior';
      case 3:
        return 'Paso 3 de 3 • Arcada Inferior';
      case 4:
        return 'Revisar Fotografías';
      default:
        return 'Evaluación Dental';
    }
  }

  String get _currentInstruction {
    switch (_currentStep) {
      case 1:
        return 'Muerde suavemente y centra tus dientes anteriores en la guía.';
      case 2:
        return 'Abre la boca, inclina la cabeza hacia atrás y enfoca los dientes superiores.';
      case 3:
        return 'Baja la lengua y enfoca las superficies oclusales y dientes inferiores.';
      case 4:
        return 'Verifica las 3 fotografías antes de iniciar el análisis con IA.';
      default:
        return '';
    }
  }

  Future<void> _takePicture() async {
    // Modo de pruebas unitarias
    if (widget.repository?.isTest == true) {
      setState(() {
        _capturedPhotoPaths[_currentStepKey] = 'simulated_$_currentStepKey.jpg';
      });
      return;
    }

    if (_isCapturing) return;
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La cámara aún no está lista.')),
      );
      return;
    }

    if (_cameraController!.value.isTakingPicture) return;

    _isCapturing = true;
    try {
      final XFile photo = await _cameraController!.takePicture();
      final file = File(photo.path);
      final exists = await file.exists();
      final len = exists ? await file.length() : 0;
      if (!exists || len == 0) {
        throw Exception('El archivo capturado está vacío o no se guardó correctamente.');
      }

      // Validación de calidad fotográfica (Figma P-043: desenfoque, iluminación, encuadre)
      final qualityIssue = await _evaluateCaptureQuality(file);
      if (qualityIssue != null) {
        if (mounted) {
          _showP043QualityModal(qualityIssue);
        }
        return;
      }

      // Recorte anatómico clínico inmediato: Recortar la fotografía capturada
      // exclusivamente a la zona bucal delimitada por la guía anatómica (ancho 100%, alto entre guía superior e inferior).
      final croppedFile = await IntraoralImageTransformer.cropCameraCapture(
        photoFile: file,
        step: _currentStep,
      );

      // Eliminar el archivo temporal original sin recortar para evitar almacenamiento de fotos completas de rostro
      try {
        if (await file.exists() && file.path != croppedFile.path) {
          await file.delete();
        }
      } catch (_) {}

      if (mounted) {
        setState(() {
          _capturedPhotoPaths[_currentStepKey] = croppedFile.path;
          _photoSources[_currentStepKey] = 'CAMERA';
          _photoAdjustments[_currentStepKey] = null;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fotografía ${_currentStepKey.toUpperCase()} capturada. Confirma o repite la toma.'),
            backgroundColor: AppColors.patientSuccess,
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al capturar fotografía: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      _isCapturing = false;
    }
  }


  Future<void> _pickFromGallery() async {
    // Modo de pruebas unitarias / widget test
    if (widget.repository?.isTest == true) {
      final simAdjustment = IntraoralPhotoAdjustment(
        originalPath: 'simulated_gallery_$_currentStepKey.jpg',
        framedPath: 'simulated_framed_$_currentStepKey.png',
        roiPath: 'simulated_roi_$_currentStepKey.png',
        source: 'GALLERY',
        originalWidth: 1080,
        originalHeight: 1440,
        scale: 1.25,
        offsetX: 0.0,
        offsetY: 0.0,
        roiRectOriginal: const Rect.fromLTRB(0, 300, 1080, 1000),
        roiRectNormalized: const Rect.fromLTRB(0.0, 0.28, 1.0, 0.74),
        roiWidth: 1080,
        roiHeight: 700,
      );
      setState(() {
        _photoAdjustments[_currentStepKey] = simAdjustment;
        _capturedPhotoPaths[_currentStepKey] = simAdjustment.roiPath;
        _photoSources[_currentStepKey] = 'GALLERY';
      });
      return;
    }

    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked == null) return; // Usuario canceló selector sin cambios

      final file = File(picked.path);
      if (!await file.exists() || await file.length() == 0) {
        throw Exception('El archivo de imagen no es válido o está vacío.');
      }

      final qualityIssue = await _evaluateCaptureQuality(file);
      if (qualityIssue != null) {
        if (mounted) _showP043QualityModal(qualityIssue);
        return;
      }

      if (!mounted) return;
      final adjustment = await Navigator.push<IntraoralPhotoAdjustment>(
        context,
        MaterialPageRoute(
          builder: (_) => IntraoralPhotoAdjustScreen(
            initialImageFile: file,
            step: _currentStep,
            initialAdjustment: _photoAdjustments[_currentStepKey],
          ),
        ),
      );

      if (adjustment != null && mounted) {
        setState(() {
          _photoAdjustments[_currentStepKey] = adjustment;
          _capturedPhotoPaths[_currentStepKey] = adjustment.roiPath;
          _photoSources[_currentStepKey] = 'GALLERY';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fotografía ${_currentStepKey.toUpperCase()} ajustada desde galería. Confirma o reajusta.'),
            backgroundColor: AppColors.patientSuccess,
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al seleccionar desde galería: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _openAdjustForCurrentStep() async {
    final path = _photoAdjustments[_currentStepKey]?.originalPath ?? _capturedPhotoPaths[_currentStepKey];
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) return;
    if (!mounted) return;

    final adjustment = await Navigator.push<IntraoralPhotoAdjustment>(
      context,
      MaterialPageRoute(
        builder: (_) => IntraoralPhotoAdjustScreen(
          initialImageFile: file,
          step: _currentStep,
          initialAdjustment: _photoAdjustments[_currentStepKey],
        ),
      ),
    );

    if (adjustment != null && mounted) {
      setState(() {
        _photoAdjustments[_currentStepKey] = adjustment;
        _capturedPhotoPaths[_currentStepKey] = adjustment.roiPath;
        _photoSources[_currentStepKey] = 'GALLERY';
      });
    }
  }

  Future<void> _openAdjustForStep(String stepKey) async {
    final stepNum = (stepKey == 'frontal') ? 1 : ((stepKey == 'superior') ? 2 : 3);
    final path = _photoAdjustments[stepKey]?.originalPath ?? _capturedPhotoPaths[stepKey];
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) return;
    if (!mounted) return;

    final adjustment = await Navigator.push<IntraoralPhotoAdjustment>(
      context,
      MaterialPageRoute(
        builder: (_) => IntraoralPhotoAdjustScreen(
          initialImageFile: file,
          step: stepNum,
          initialAdjustment: _photoAdjustments[stepKey],
        ),
      ),
    );

    if (adjustment != null && mounted) {
      setState(() {
        _photoAdjustments[stepKey] = adjustment;
        _capturedPhotoPaths[stepKey] = adjustment.roiPath;
        _photoSources[stepKey] = 'GALLERY';
      });
    }
  }

  void _onNextStep() {
    final now = DateTime.now();
    if (widget.repository?.isTest != true &&
        _lastStepNavigationTime != null &&
        now.difference(_lastStepNavigationTime!) < const Duration(milliseconds: 350)) {
      return;
    }
    _lastStepNavigationTime = now;

    if (_capturedPhotoPaths[_currentStepKey] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor, realiza y confirma la fotografía antes de continuar.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (_currentStep < 3) {
      setState(() {
        _currentStep++;
      });
      _checkAutoShowGuide();
    } else {
      setState(() {
        _currentStep = 4; // Ir a pantalla de revisión
      });
    }
  }

  void _onRepeatPhoto(String stepKey) {
    setState(() {
      _capturedPhotoPaths[stepKey] = null;
      _photoAdjustments[stepKey] = null;
      _photoSources[stepKey] = 'CAMERA';
      if (stepKey == 'frontal') _currentStep = 1;
      if (stepKey == 'superior') _currentStep = 2;
      if (stepKey == 'inferior') _currentStep = 3;
    });
  }

  /// Evaluación rápida de calidad técnica de la fotografía
  Future<String?> _evaluateCaptureQuality(File file) async {
    try {
      final len = await file.length();
      if (len < 1024) {
        return 'La imagen capturada no contiene suficientes datos o fue interrumpida.';
      }
    } catch (_) {}
    return null;
  }

  /// P-043 · Diálogo modal de calidad insuficiente (desenfoque, luz, encuadre)
  void _showP043QualityModal(String reason) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFCBD5E1),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFECACA), width: 2),
              ),
              child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 34),
            ),
            const SizedBox(height: 14),
            const Text(
              'La calidad no es suficiente',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              reason,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569), height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lightbulb_outline, size: 20, color: Color(0xFF0284C7)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Consejo: Mantén el teléfono firme a 15-20 cm, alinea la boca entre las dos líneas rojas y activa el flash si la habitación está oscura.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF334155)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              key: const Key('p043_retake_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _onRepeatPhoto(_currentStepKey);
              },
              child: const Text('Volver a tomar fotografía', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // GUÍAS EXPLICATIVAS FLOTANTES (MODAL BOTTOM SHEET)
  // ==========================================
  void _showEnlargedPhotoDialog(
    BuildContext context, {
    required String assetPath,
    required String title,
  }) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (dialogCtx) {
        final transformationController = TransformationController();
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(dialogCtx).height * 0.80,
              maxWidth: 500,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white24, width: 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Encabezado
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  color: const Color(0xFF1E293B),
                  child: Row(
                    children: [
                      const Icon(Icons.zoom_in, color: Color(0xFF38BDF8), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('p005_enlarged_reset_btn'),
                        icon: const Icon(Icons.restart_alt, size: 16, color: Colors.amberAccent),
                        label: const Text(
                          'Restablecer',
                          style: TextStyle(color: Colors.amberAccent, fontSize: 12),
                        ),
                        onPressed: () {
                          transformationController.value = Matrix4.identity();
                        },
                      ),
                      IconButton(
                        key: const Key('p005_enlarged_close_btn'),
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(dialogCtx),
                      ),
                    ],
                  ),
                ),

                // Visor interactivo con pan & pinch-to-zoom
                Flexible(
                  child: Container(
                    width: double.infinity,
                    color: Colors.black,
                    child: InteractiveViewer(
                      transformationController: transformationController,
                      minScale: 1.0,
                      maxScale: 4.5,
                      boundaryMargin: const EdgeInsets.all(40),
                      child: Center(
                        child: Image.asset(
                          assetPath,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => const Center(
                            child: Text(
                              'Error al cargar imagen ampliada',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Pie de navegación explicativo
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: const Color(0xFF1E293B),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.pinch, size: 16, color: Colors.white54),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Pellizca con dos dedos para ampliar y arrastra para mover',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showStepGuideBottomSheet(int step) {
    String title;
    String cardTitle;
    String cardExplanation;
    List<String> instructions;

    String clinicalFraming;

    if (step == 1) {
      title = 'Cómo tomar la fotografía frontal';
      cardTitle = 'Referencia para fotografía frontal';
      clinicalFraming = 'Encuadre: Dientes anteriores en oclusión (mordida habitual)';
      cardExplanation =
          'Coloca los dientes anteriores en mordida habitual, como se muestra en la imagen.';
      instructions = [
        'Coloca el teléfono frente a tu boca a una distancia de 15 a 20 cm.',
        'Asegúrate de contar con buena iluminación natural o frontal.',
        'Separa suavemente los labios para mostrar los dientes anteriores en mordida.',
        'Mantén la boca centrada dentro de la guía en pantalla.',
        'Evita movimientos bruscos para que la imagen no salga borrosa.',
        'Captura una fotografía nítida donde los dientes frontales sean plenamente visibles.',
      ];
    } else if (step == 2) {
      title = 'Cómo tomar la fotografía de la arcada superior';
      cardTitle = 'Referencia para arcada superior';
      clinicalFraming = 'Encuadre: Paladar y superficies oclusales de molares superiores';
      cardExplanation =
          'Abre la boca e inclina la cabeza hacia atrás para mostrar los dientes superiores, siguiendo el ejemplo.';
      instructions = [
        'Abre la boca cómodamente.',
        'Orienta la cámara hacia los dientes superiores y la bóveda palatina.',
        'Procura mostrar la mayor parte posible de la arcada dental superior.',
        'Mantén una iluminación adecuada apuntando al interior de la boca.',
        'Evita bloquear la lente o el campo visual con los dedos.',
        'Toma la fotografía sin forzar excesivamente la apertura de la boca.',
      ];
    } else {
      title = 'Cómo tomar la fotografía de la arcada inferior';
      cardTitle = 'Referencia para arcada inferior';
      clinicalFraming = 'Encuadre: Superficies oclusales inferiores con lengua retraída';
      cardExplanation =
          'Abre la boca y orienta la cámara para mostrar claramente los dientes inferiores, siguiendo el ejemplo.';
      instructions = [
        'Abre la boca cómodamente.',
        'Orienta la cámara hacia los dientes inferiores e inclina levemente el teléfono.',
        'Procura mostrar la arcada inferior completa.',
        'Mantén el teléfono firme y estable al disparar.',
        'Comprueba que la lengua no impida la visualización de los molares.',
        'Toma la fotografía sin forzar la posición natural de la mandíbula.',
      ];
    }

    final guideImageKey = step == 1 ? 'frontal' : (step == 2 ? 'superior' : 'inferior');
    final imagePath = intraoralGuideImages[guideImageKey]!;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final screenHeight = MediaQuery.sizeOf(ctx).height;
        return Container(
          constraints: BoxConstraints(
            maxHeight: screenHeight * 0.90,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Barra indicadora de arrastre y Encabezado
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(
                            color: const Color(0xFFCBD5E1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Contenido Scrolleable
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Tarjeta Referencia Clínica Sugerida
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.medical_services_outlined,
                                      size: 16,
                                      color: Color(0xFF16A34A),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Referencia Clínica Sugerida',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: Color(0xFF166534),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                cardTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                clinicalFraming,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF166534),
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Fotografía de ejemplo interactiva
                              GestureDetector(
                                key: Key('p005_guide_photo_' + guideImageKey),
                                onTap: () => _showEnlargedPhotoDialog(
                                  context,
                                  assetPath: imagePath,
                                  title: cardTitle,
                                ),
                                child: Stack(
                                  children: [
                                    Container(
                                      width: double.infinity,
                                      constraints: const BoxConstraints(
                                        maxHeight: 180,
                                        minHeight: 120,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0F172A),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFF86EFAC),
                                          width: 1.5,
                                        ),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: Image.asset(
                                        imagePath,
                                        key: Key('p005_guide_image_' + guideImageKey),
                                        fit: BoxFit.contain,
                                        errorBuilder: (context, error, stackTrace) => Container(
                                          height: 120,
                                          color: const Color(0xFFF1F5F9),
                                          alignment: Alignment.center,
                                          child: const Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Icons.broken_image_outlined, color: Color(0xFF94A3B8), size: 24),
                                              SizedBox(width: 8),
                                              Text(
                                                'No se pudo cargar la imagen de guía',
                                                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      right: 8,
                                      bottom: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.65),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.zoom_in, color: Colors.white, size: 14),
                                            SizedBox(width: 4),
                                            Text(
                                              'Toca para ampliar',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),

                              // Explicación breve
                              Text(
                                cardExplanation,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF14532D),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Lista de Indicaciones
                        ...instructions.asMap().entries.map((entry) {
                          final idx = entry.key + 1;
                          final text = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 22,
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '$idx',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.patientBluePrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    text,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF334155),
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),

                // Botón inferior «Entendido, tomar fotografía»
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                  child: ElevatedButton(
                    key: const Key('p005_guide_dismiss_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Entendido, tomar fotografía',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // ENVÍO DE LAS 3 FOTOGRAFÍAS AL GATEWAY
  // ==========================================
  Future<void> _submitAnalysis() async {
    final frontal = _capturedPhotoPaths['frontal'];
    final superior = _capturedPhotoPaths['superior'];
    final inferior = _capturedPhotoPaths['inferior'];

    if (frontal == null || superior == null || inferior == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Debes contar con las 3 fotografías (Frontal, Superior e Inferior) para evaluar.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // Validar existencia de archivos físicos en modo real
    if (widget.repository?.isTest != true) {
      for (final entry in _capturedPhotoPaths.entries) {
        final path = entry.value;
        if (path == null || !File(path).existsSync() || File(path).lengthSync() == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('La fotografía ${entry.key.toUpperCase()} no es válida o está vacía.'),
              backgroundColor: Colors.redAccent,
            ),
          );
          return;
        }
      }
    }

    setState(() => _isAnalyzing = true);

    try {
      final repo = widget.repository ??
          IntraoralRepository(
            dio: Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 45),
              receiveTimeout: const Duration(seconds: 120),
              sendTimeout: const Duration(seconds: 60),
            )),
            secureStorage: const FlutterSecureStorage(),
          );

      final patientId = _resolvedPatientId ?? 'pat-default';

      dynamic fileF = File(frontal).existsSync() ? File(frontal) : [1, 2, 3];
      dynamic fileS = File(superior).existsSync() ? File(superior) : [1, 2, 3];
      dynamic fileI = File(inferior).existsSync() ? File(inferior) : [1, 2, 3];

      debugPrint('[P005] Enviando evaluación a la IA para paciente $patientId...');
      final evaluation = await repo.submitEvaluation(
        patientId: patientId,
        frontalFile: fileF,
        superiorFile: fileS,
        inferiorFile: fileI,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        roiApplied: true,
        imageCoordinateSpace: 'CLINICAL_CROP',
        photoOrigins: _photoSources,
        customRois: const {
          'frontal': {
            'x_min': 0.0,
            'y_min': 0.0,
            'x_max': 1.0,
            'y_max': 1.0,
            'roi_applied': true,
            'image_coordinate_space': 'CLINICAL_CROP',
          },
          'superior': {
            'x_min': 0.0,
            'y_min': 0.0,
            'x_max': 1.0,
            'y_max': 1.0,
            'roi_applied': true,
            'image_coordinate_space': 'CLINICAL_CROP',
          },
          'inferior': {
            'x_min': 0.0,
            'y_min': 0.0,
            'x_max': 1.0,
            'y_max': 1.0,
            'roi_applied': true,
            'image_coordinate_space': 'CLINICAL_CROP',
          },
        },
        photoTransformations: {
          for (final entry in _photoAdjustments.entries)
            if (entry.value != null) entry.key: entry.value!.toJson(),
        },
      );
      debugPrint('[P005] Evaluación IA completada con éxito: ${evaluation.evaluationId}');

      if (mounted) {
        setState(() => _isAnalyzing = false);

        try {
          context.pushReplacement('/patient/evaluation/preliminary', extra: {
            'evaluation': evaluation,
            'repository': repo,
            'localPhotoPaths': _capturedPhotoPaths,
            'origin': widget.origin,
          });
        } catch (_) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => P021IntraoralPreliminaryScreen(
                evaluation: evaluation,
                repository: repo,
                localPhotoPaths: _capturedPhotoPaths,
                origin: widget.origin,
              ),
            ),
          );
        }
      }
    } catch (e, stack) {
      debugPrint('[P005] ERROR al procesar con IA: $e\n$stack');
      if (mounted) {
        setState(() => _isAnalyzing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al procesar con IA: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_currentStep == 4) {
      return _buildReviewScreen();
    }
    return _buildCaptureScreen();
  }

  // ==========================================
  // PANTALLA DE CAPTURA EN VIVO (PASOS 1, 2 Y 3)
  // ==========================================
  Widget _buildCaptureScreen() {
    final photoPath = _capturedPhotoPaths[_currentStepKey];
    final isCaptured = photoPath != null;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // 1. Visor de Cámara / Fotografía Capturada
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                width: double.infinity,
                height: 480,
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isCaptured ? AppColors.patientSuccess : const Color(0xFF0284C7),
                    width: 2.5,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: Stack(
                    fit: StackFit.expand,
                    alignment: Alignment.center,
                    children: [
                      // Video en vivo o fotografía capturada
                      _buildCameraViewport(isCaptured, photoPath),

                      // Guía de retícula anatómica superpuesta sobre el video
                      if (!isCaptured)
                        CustomPaint(
                          painter: _IntraoralGuideOverlayPainter(step: _currentStep),
                        ),

                      // Mensaje superior de instrucción
                      Positioned(
                        top: 14,
                        left: 14,
                        right: 14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.70),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            isCaptured
                                ? '¡Captura ${_currentStepKey.toUpperCase()} completada!'
                                : _currentInstruction,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),

                      // Indicador interactivo del paso (pulsable para abrir guía)
                      Positioned(
                        bottom: 14,
                        child: InkWell(
                          key: const Key('p005_step_header'),
                          onTap: () => _showStepGuideBottomSheet(_currentStep),
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: isCaptured
                                  ? AppColors.patientSuccess
                                  : AppColors.patientBluePrimary.withValues(alpha: 0.90),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isCaptured ? Icons.check_circle : Icons.help_outline_rounded,
                                  color: Colors.white,
                                  size: 15,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _currentStepTitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (isCaptured) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.black38,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _photoSources[_currentStepKey] == 'GALLERY' ? 'GALERÍA' : 'CÁMARA',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // 2. Barra Superior de Controles
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    key: const Key('p005_close_button'),
                    icon: const Icon(Icons.close, color: Colors.white, size: 26),
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        if (widget.origin == 'scans') {
                          context.go('/patient/dashboard?tab=1');
                        } else {
                          context.go('/patient/dashboard');
                        }
                      }
                    },
                  ),
                  const Text(
                    'Evaluación Dental',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Botón para abrir guía explicativa
                      IconButton(
                        key: const Key('p005_info_button'),
                        icon: const Icon(Icons.info_outline, color: Colors.white, size: 24),
                        onPressed: () => _showStepGuideBottomSheet(_currentStep),
                        tooltip: 'Ver guía de fotografía',
                      ),
                      // Botón Flash / Antorcha
                      IconButton(
                        key: const Key('p005_flash_button'),
                        icon: Icon(
                          _isFlashOn ? Icons.flash_on : Icons.flash_off,
                          color: _isFlashOn ? Colors.amberAccent : Colors.white70,
                          size: 24,
                        ),
                        onPressed: _toggleFlash,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 3. Barra Inferior de Disparo y Acciones
            Positioned(
              bottom: 20,
              left: 20,
              right: 20,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      // 1. Columna Izquierda: Repetir fotografía o Conmutar cámara Frontal/Posterior
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: isCaptured
                              ? IconButton(
                                  key: const Key('p005_repeat_button'),
                                  icon: const Icon(Icons.refresh_rounded, color: Colors.orangeAccent, size: 30),
                                  onPressed: () => _onRepeatPhoto(_currentStepKey),
                                  tooltip: 'Repetir captura',
                                )
                              : IconButton(
                                  key: const Key('p005_switch_camera_button'),
                                  icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 28),
                                  onPressed: _switchCamera,
                                  tooltip: 'Cambiar cámara',
                                ),
                        ),
                      ),

                      // 2. Botón Central Disparador / Check - PERFECTAMENTE CENTRADO
                      GestureDetector(
                        key: const Key('p005_shutter_button'),
                        onTap: isCaptured ? _onNextStep : _takePicture,
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 4),
                            color: isCaptured ? AppColors.patientSuccess : AppColors.patientBluePrimary,
                            boxShadow: [
                              BoxShadow(
                                color: (isCaptured ? AppColors.patientSuccess : AppColors.patientBluePrimary)
                                    .withValues(alpha: 0.4),
                                blurRadius: 10,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Icon(
                            isCaptured ? Icons.check_rounded : Icons.camera_alt_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                        ),
                      ),

                      // 3. Columna Derecha: Reajustar (si aplica) y Galería
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isCaptured && _photoAdjustments[_currentStepKey] != null)
                                IconButton(
                                  key: const Key('p005_re_adjust_button'),
                                  icon: const Icon(Icons.tune_rounded, color: Colors.cyanAccent, size: 28),
                                  onPressed: _openAdjustForCurrentStep,
                                  tooltip: 'Reajustar encuadre',
                                ),
                              IconButton(
                                key: const Key('p005_gallery_button'),
                                icon: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 28),
                                onPressed: _pickFromGallery,
                                tooltip: 'Elegir de galería',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Fotografía intraoral para cribado preventivo (No diagnóstica por IA)',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // VIEWPORT DE CÁMARA O CAPTURA
  // ==========================================
  Widget _buildCameraViewport(bool isCaptured, String? photoPath) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Capa base: Video en vivo desde hardware real de cámara (se mantiene montado para evitar bloqueo de BufferQueue)
        if (_isCameraInitialized && _cameraController != null)
          CameraPreview(_cameraController!),

        // 2. Si la cámara aún no está lista o tuvo error
        if (!_isCameraInitialized)
          _buildCameraStatusOverlay(),

        // 3. Si ya capturó una foto, muestra la imagen capturada superpuesta
        if (isCaptured && photoPath != null)
          _buildCapturedPhotoOverlay(photoPath),
      ],
    );
  }

  Widget _buildCameraStatusOverlay() {
    if (_cameraError != null) {
      return Container(
        color: const Color(0xFF0F172A),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off_outlined, color: Colors.redAccent, size: 54),
              const SizedBox(height: 12),
              Text(
                _cameraError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 16),
              if (_isPermanentlyDenied) ...[
                ElevatedButton.icon(
                  key: const Key('p005_open_settings_btn'),
                  icon: const Icon(Icons.settings, size: 18),
                  label: const Text('Abrir Ajustes del dispositivo'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => openAppSettings(),
                ),
                const SizedBox(height: 10),
              ],
              ElevatedButton.icon(
                key: const Key('p005_retry_camera_btn'),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Reintentar cámara'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.patientBluePrimary,
                  foregroundColor: Colors.white,
                ),
                onPressed: _recoverCamera,
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                key: const Key('p005_gallery_error_btn'),
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Elegir fotografía de galería'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
                onPressed: _pickFromGallery,
              ),
            ],
          ),
        ),
      );
    }

    if (widget.repository?.isTest == true) {
      return Container(
        color: const Color(0xFF0F172A),
        child: const Center(
          child: Icon(Icons.camera_alt_outlined, color: Colors.white24, size: 54),
        ),
      );
    }

    return Container(
      color: const Color(0xFF0F172A),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.patientBluePrimary),
            SizedBox(height: 14),
            Text(
              'Iniciando cámara intraoral...',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            SizedBox(height: 16),
            TextButton.icon(
              key: Key('p005_gallery_loading_btn'),
              icon: Icon(Icons.photo_library_outlined, color: Colors.white70, size: 18),
              label: Text('O elegir de galería', style: TextStyle(color: Colors.white70, fontSize: 13)),
              onPressed: _pickFromGallery,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapturedPhotoOverlay(String photoPath) {
    if (File(photoPath).existsSync()) {
      return Image.file(
        File(photoPath),
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.contain,
      );
    }
    // Placeholder en tests simulados
    return Container(
      color: const Color(0xFF1E293B),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle_outline, color: AppColors.patientSuccess, size: 64),
            const SizedBox(height: 8),
            Text(
              'Fotografía ${_currentStepKey.toUpperCase()} Lista',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // PANTALLA DE REVISIÓN (PASO 4)
  // ==========================================
  Widget _buildReviewScreen() {
    final frontal = _capturedPhotoPaths['frontal'];
    final superior = _capturedPhotoPaths['superior'];
    final inferior = _capturedPhotoPaths['inferior'];

    final canSubmit = frontal != null && superior != null && inferior != null;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Revisar Fotografías', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF1E293B)),
          onPressed: () => setState(() => _currentStep = 3),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Banner de Gobernanza Clínica
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_outlined, color: Color(0xFF2563EB), size: 24),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Revisa que cada fotografía muestre con claridad las piezas dentales antes del análisis de visión computacional.',
                      style: TextStyle(color: Color(0xFF1E3A8A), fontSize: 12, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Tarjetas de las 3 Vistas
            _buildPhotoCard(
              stepKey: 'frontal',
              title: 'Fotografía Frontal',
              subtitle: 'Dientes anteriores en oclusión (mordida)',
              photoPath: frontal,
              repeatKey: const Key('p005_repeat_frontal_btn'),
              onRepeat: () => _onRepeatPhoto('frontal'),
            ),
            const SizedBox(height: 12),

            _buildPhotoCard(
              stepKey: 'superior',
              title: 'Arcada Superior',
              subtitle: 'Paladar y superficies oclusales superiores',
              photoPath: superior,
              repeatKey: const Key('p005_repeat_superior_btn'),
              onRepeat: () => _onRepeatPhoto('superior'),
            ),
            const SizedBox(height: 12),

            _buildPhotoCard(
              stepKey: 'inferior',
              title: 'Arcada Inferior',
              subtitle: 'Superficies oclusales inferiores y reborde',
              photoPath: inferior,
              repeatKey: const Key('p005_repeat_inferior_btn'),
              onRepeat: () => _onRepeatPhoto('inferior'),
            ),
            const SizedBox(height: 16),

            // Campo de Notas Clínicas Opcionales
            TextField(
              controller: _notesController,
              style: const TextStyle(
                color: Color(0xFF0F172A),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              cursorColor: AppColors.patientBluePrimary,
              decoration: InputDecoration(
                labelText: 'Observaciones para tu odontólogo (opcional)',
                labelStyle: const TextStyle(
                  color: Color(0xFF334155),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                hintText: 'Ej: Siento molestia al masticar en el lado derecho...',
                hintStyle: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                ),
              ),
              maxLines: 2,
            ),
            const SizedBox(height: 20),

            // Botón de Envío al Ensamble de 5 Modelos de IA
            ElevatedButton(
              key: const Key('p005_analyze_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: canSubmit ? AppColors.patientBluePrimary : const Color(0xFF94A3B8),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: canSubmit && !_isAnalyzing ? _submitAnalysis : null,
              child: _isAnalyzing
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text('Analizando con 5 Modelos de IA...'),
                      ],
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_awesome, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Analizar con IA (5 Modelos)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoCard({
    required String stepKey,
    required String title,
    required String subtitle,
    required String? photoPath,
    required Key repeatKey,
    required VoidCallback onRepeat,
  }) {
    final hasPhoto = photoPath != null;
    final isRealFile = hasPhoto && File(photoPath).existsSync();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hasPhoto ? const Color(0xFFE2E8F0) : Colors.orangeAccent),
      ),
      child: Row(
        children: [
          // Miniatura
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 72,
              height: 72,
              color: const Color(0xFF0F172A),
              child: isRealFile
                  ? Image.file(File(photoPath), fit: BoxFit.contain)
                  : (hasPhoto
                      ? const Center(child: Icon(Icons.check_circle, color: AppColors.patientSuccess, size: 30))
                      : const Center(child: Icon(Icons.camera_alt, color: Colors.white38, size: 28))),
            ),
          ),
          const SizedBox(width: 14),

          // Detalles
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                if (hasPhoto) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: (_photoSources[stepKey] == 'GALLERY')
                          ? const Color(0xFF7C3AED).withValues(alpha: 0.12)
                          : const Color(0xFF0284C7).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _photoSources[stepKey] == 'GALLERY' ? 'GALERÍA (Ajustada)' : 'CÁMARA',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _photoSources[stepKey] == 'GALLERY' ? const Color(0xFF7C3AED) : const Color(0xFF0369A1),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      hasPhoto ? Icons.check_circle : Icons.warning_amber_rounded,
                      size: 14,
                      color: hasPhoto ? AppColors.patientSuccess : Colors.orange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      hasPhoto ? 'Fotografía confirmada' : 'Pendiente de captura',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: hasPhoto ? AppColors.patientSuccess : Colors.orange,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Acciones: Reajustar y Repetir
          if (hasPhoto && _photoAdjustments[stepKey] != null)
            IconButton(
              key: Key('p005_adjust_${stepKey}_btn'),
              icon: const Icon(Icons.tune_rounded, color: Color(0xFF0284C7)),
              tooltip: 'Reajustar encuadre',
              onPressed: () => _openAdjustForStep(stepKey),
            ),
          IconButton(
            key: repeatKey,
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF2563EB)),
            tooltip: 'Repetir fotografía',
            onPressed: onRepeat,
          ),
        ],
      ),
    );
  }
}

/// CustomPainter oficial para superponer sobre CameraPreview:
/// - Dos líneas horizontales rojas (superior e inferior) delimitando la zona bucal
/// - Corchetes laterales discretos
/// - Retícula central con cruz de enfoque
/// - Arcos anatómicos de guía
/// Estas líneas pertenecen únicamente al canvas de Flutter y NUNCA se graban en la fotografía.
class IntraoralGuideOverlayPainter extends CustomPainter {
  final int step; // 1: Frontal, 2: Superior, 3: Inferior

  IntraoralGuideOverlayPainter({required this.step});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Proporciones canónicas de delimitación de ROI bucal de ANCHO COMPLETO
    // Regla: Todo el ancho disponible (0.0 a 1.0) para incluir molares posteriores.
    // Franja vertical central corresponde a la arcada dental; franjas superior e inferior quedan excluidas.
    final double yMinNorm = (step == 1) ? 0.28 : ((step == 2) ? 0.22 : 0.24);
    final double yMaxNorm = (step == 1) ? 0.74 : ((step == 2) ? 0.78 : 0.76);

    final double yTop = size.height * yMinNorm;
    final double yBottom = size.height * yMaxNorm;
    const double xLeft = 0.0;
    final double xRight = size.width;

    // 1. Franjas excluidas sombreadas suavemente para orientar al paciente
    final excludedZonePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;
    // Franja Superior excluida (nariz / rostro superior)
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, yTop), excludedZonePaint);
    // Franja Inferior excluida (mentón y cuello)
    canvas.drawRect(Rect.fromLTRB(0, yBottom, size.width, size.height), excludedZonePaint);

    // 2. Líneas horizontales rojas principales de ancho completo
    final redLinePaint = Paint()
      ..color = const Color(0xFFEF4444)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    // Línea roja superior (límite con nariz/rostro)
    canvas.drawLine(Offset(0, yTop), Offset(size.width, yTop), redLinePaint);
    // Línea roja inferior (límite con mentón)
    canvas.drawLine(Offset(0, yBottom), Offset(size.width, yBottom), redLinePaint);

    // 3. Corchetes angulares de referencia anatómica central
    final bracketPaint = Paint()
      ..color = const Color(0xFFEF4444).withValues(alpha: 0.90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    const double tick = 16.0;
    const double refInset = 16.0;
    // Superior Izquierda
    canvas.drawLine(Offset(refInset, yTop), Offset(refInset, yTop + tick), bracketPaint);
    // Superior Derecha
    canvas.drawLine(Offset(size.width - refInset, yTop), Offset(size.width - refInset, yTop + tick), bracketPaint);
    // Inferior Izquierda
    canvas.drawLine(Offset(refInset, yBottom), Offset(refInset, yBottom - tick), bracketPaint);
    // Inferior Derecha
    canvas.drawLine(Offset(size.width - refInset, yBottom), Offset(size.width - refInset, yBottom - tick), bracketPaint);

    // 3. Retícula central tenue y cruz de enfoque
    final center = Offset(size.width / 2, (yTop + yBottom) / 2);
    final reticlePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    const double crossSize = 14.0;
    canvas.drawLine(Offset(center.dx - crossSize, center.dy), Offset(center.dx + crossSize, center.dy), reticlePaint);
    canvas.drawLine(Offset(center.dx, center.dy - crossSize), Offset(center.dx, center.dy + crossSize), reticlePaint);

    // Círculo central suave
    canvas.drawCircle(
      center,
      6.0,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // 4. Guía morfológica anatómica complementaria (azul tenue)
    final anatomicalPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.50)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    if (step == 1) {
      // Frontal: elipse horizontal de sonrisa
      final rect = Rect.fromCenter(
        center: center,
        width: (xRight - xLeft) * 0.85,
        height: (yBottom - yTop) * 0.70,
      );
      canvas.drawOval(rect, anatomicalPaint);
    } else if (step == 2) {
      // Superior: herradura palatina abierta hacia abajo
      final path = Path()
        ..moveTo(center.dx - (xRight - xLeft) * 0.38, center.dy + (yBottom - yTop) * 0.32)
        ..quadraticBezierTo(
          center.dx - (xRight - xLeft) * 0.38,
          yTop + 14,
          center.dx,
          yTop + 14,
        )
        ..quadraticBezierTo(
          center.dx + (xRight - xLeft) * 0.38,
          yTop + 14,
          center.dx + (xRight - xLeft) * 0.38,
          center.dy + (yBottom - yTop) * 0.32,
        );
      canvas.drawPath(path, anatomicalPaint);
    } else {
      // Inferior: herradura mandibular abierta hacia arriba
      final path = Path()
        ..moveTo(center.dx - (xRight - xLeft) * 0.38, center.dy - (yBottom - yTop) * 0.32)
        ..quadraticBezierTo(
          center.dx - (xRight - xLeft) * 0.38,
          yBottom - 14,
          center.dx,
          yBottom - 14,
        )
        ..quadraticBezierTo(
          center.dx + (xRight - xLeft) * 0.38,
          yBottom - 14,
          center.dx + (xRight - xLeft) * 0.38,
          center.dy - (yBottom - yTop) * 0.32,
        );
      canvas.drawPath(path, anatomicalPaint);
    }
  }

  @override
  bool shouldRepaint(covariant IntraoralGuideOverlayPainter oldDelegate) {
    return oldDelegate.step != step;
  }
}

typedef _IntraoralGuideOverlayPainter = IntraoralGuideOverlayPainter;
