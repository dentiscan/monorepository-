import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/radiograph_repository.dart';

class O030UploadRadiographScreen extends StatefulWidget {
  final String patientId;
  final String? patientName;
  final RadiographRepository? repository;

  const O030UploadRadiographScreen({
    super.key,
    required this.patientId,
    this.patientName,
    this.repository,
  });

  @override
  State<O030UploadRadiographScreen> createState() => _O030UploadRadiographScreenState();
}

class _O030UploadRadiographScreenState extends State<O030UploadRadiographScreen> {
  late final RadiographRepository _repository;
  late String _currentPatientId;
  late String _currentPatientName;

  String? _selectedFilename;
  Uint8List? _selectedFileBytes;
  int _fileSizeBytes = 0;
  String? _validationError;
  bool _isUploading = false;
  final TextEditingController _notesCtrl = TextEditingController();

  final List<String> _allowedExtensions = ['.jpg', '.jpeg', '.png', '.dcm'];
  static const int _maxBytes = 20 * 1024 * 1024; // 20 MB

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? RadiographRepository();
    _currentPatientId = widget.patientId;
    _currentPatientName = widget.patientName ?? 'Paciente Asignado';
  }

  void _onSelectSampleImage({String filename = 'panoramica_clinica_ejemplo.jpg', int size = 2500000}) {
    // Generar bytes simulados de imagen PNG válida para pruebas
    final dummyBytes = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ]);

    _processSelectedFile(filename, dummyBytes, size);
  }

  void _processSelectedFile(String filename, Uint8List bytes, int sizeBytes) {
    setState(() {
      _validationError = null;
    });

    final ext = filename.substring(filename.lastIndexOf('.')).toLowerCase();

    // HU0014 CA2: Validación de formato
    if (!_allowedExtensions.contains(ext)) {
      setState(() {
        _validationError = 'Formato no compatible. Solo se admiten archivos de imagen radiográfica (DICOM, JPG, PNG).';
        _selectedFilename = null;
        _selectedFileBytes = null;
      });
      return;
    }

    // HU0014 CA3: Validación de tamaño
    if (sizeBytes > _maxBytes) {
      setState(() {
        _validationError = 'El archivo excede el tamaño máximo permitido de 20 MB. Seleccione un archivo más ligero o comprímalo.';
        _selectedFilename = null;
        _selectedFileBytes = null;
      });
      return;
    }

    setState(() {
      _selectedFilename = filename;
      _selectedFileBytes = bytes;
      _fileSizeBytes = sizeBytes;
    });
  }

  void _showChangePatientDialog() {
    // HU0044 CA2: Cambiar paciente antes de procesar
    final patientsList = [
      {'id': _currentPatientId, 'name': _currentPatientName},
      {'id': 'patient-alt-2', 'name': 'Lucía Mendoza'},
      {'id': 'patient-alt-3', 'name': 'Ernesto Pinedo'},
      {'id': 'patient-alt-4', 'name': 'Rodrigo Silva'},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131D27),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Seleccionar Paciente',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Reasigna la radiografía a otro paciente de la clínica antes de confirmar:',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const Divider(color: Color(0xFF1E2D3D), height: 20),
              ...patientsList.map(
                (p) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF007A8C).withValues(alpha: 0.2),
                    child: Text(
                      p['name']![0],
                      style: const TextStyle(color: Color(0xFF007A8C), fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(p['name']!, style: const TextStyle(color: Colors.white, fontSize: 14)),
                  trailing: p['id'] == _currentPatientId
                      ? const Icon(Icons.check_circle, color: Color(0xFF007A8C))
                      : null,
                  onTap: () {
                    setState(() {
                      _currentPatientId = p['id']!;
                      _currentPatientName = p['name']!;
                    });
                    Navigator.of(ctx).pop();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _onUploadPressed() async {
    // HU0044 CA3: Sin selección de paciente
    if (_currentPatientId.isEmpty) {
      setState(() {
        _validationError = 'Debe seleccionar un paciente asociado para la radiografía.';
      });
      return;
    }

    if (_selectedFileBytes == null || _selectedFilename == null) {
      setState(() {
        _validationError = 'Seleccione una imagen radiográfica antes de continuar.';
      });
      return;
    }

    setState(() {
      _isUploading = true;
      _validationError = null;
    });

    try {
      await _repository.uploadRadiograph(
        patientId: _currentPatientId,
        filename: _selectedFilename!,
        fileBytes: _selectedFileBytes!,
        notes: _notesCtrl.text.trim().isNotEmpty ? _notesCtrl.text.trim() : null,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Radiografía subida y anonimizada con éxito.')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _validationError = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF007A8C);
    const darkBg = Color(0xFF0A1118);
    const cardBg = Color(0xFF131D27);
    const surfaceBorder = Color(0xFF1E2D3D);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Cargar Radiografía',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Tarjeta de Paciente Asociado (HU0044 CA1 & CA2)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: surfaceBorder),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Color(0xFF007A8C),
                  child: Icon(Icons.person, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Paciente Asociado', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(
                        _currentPatientName,
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _showChangePatientDialog,
                  icon: const Icon(Icons.swap_horiz, size: 16, color: primaryColor),
                  label: const Text('Cambiar', style: TextStyle(color: primaryColor, fontSize: 12)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Selector de Archivos y Zona de Carga (HU0014 CA1)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _validationError != null ? Colors.redAccent : surfaceBorder,
                style: BorderStyle.solid,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.cloud_upload_outlined,
                  size: 54,
                  color: primaryColor.withValues(alpha: 0.8),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Selecciona una Radiografía Panorámica',
                  style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Formatos admitidos: DICOM (.dcm), JPG, PNG • Máximo 20 MB',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                      onPressed: () => _onSelectSampleImage(filename: 'panoramica_clinica.jpg', size: 3400000),
                      icon: const Icon(Icons.photo_library, size: 18),
                      label: const Text('Seleccionar Imagen JPG'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: surfaceBorder),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                      onPressed: () => _onSelectSampleImage(filename: 'estudio_dental.dcm', size: 18000000),
                      icon: const Icon(Icons.medical_information, size: 18),
                      label: const Text('Placa DICOM (.dcm)'),
                    ),
                  ],
                ),
                // Botón para probar formato inválido (HU0014 CA2)
                TextButton(
                  onPressed: () => _processSelectedFile('historia_clinica.pdf', Uint8List(100), 50000),
                  child: const Text(
                    'Probar archivo no compatible (.pdf)',
                    style: TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Mensaje de Error de Validación si existe
          if (_validationError != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _validationError!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

          // Previsualización (HU0014 CA4)
          if (_selectedFilename != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: surfaceBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Previsualización de la Placa',
                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    height: 140,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F1722),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: surfaceBorder),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(Icons.photo_size_select_actual, size: 64, color: Colors.white24),
                        Positioned(
                          bottom: 8,
                          left: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _selectedFilename!,
                                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  '${(_fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Badge de Anonimización de Metadatos (HU0007 CA1, CA4)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.teal.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.teal.withValues(alpha: 0.4)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.shield_outlined, color: Colors.tealAccent, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Anonimización activa (HU0007): Los metadatos de identidad (nombre, DNI, equipo) serán borrados automáticamente antes de almacenar la placa.',
                            style: TextStyle(color: Colors.tealAccent, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Notas Clínicas
          TextField(
            controller: _notesCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Notas / Observaciones de la Toma (Opcional)',
              labelStyle: const TextStyle(color: Colors.white70),
              filled: true,
              fillColor: cardBg,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: surfaceBorder)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: surfaceBorder)),
            ),
          ),
          const SizedBox(height: 24),

          // Botón Confirmar Subida
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isUploading ? null : _onUploadPressed,
              icon: _isUploading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline),
              label: Text(
                _isUploading ? 'Procesando y Anonimizando...' : 'Confirmar y Guardar Radiografía',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
