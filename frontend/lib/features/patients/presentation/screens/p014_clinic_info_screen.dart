import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../appointments/data/appointment_repository.dart';

/// Pantalla Oficial P-014 · Información de la Clínica (Figma P-014 · 1984-48238)
/// Permite al paciente consultar el mapa interactivo de ubicación de su clínica odontológica,
/// su dirección exacta, estado de atención en tiempo real según horarios/feriados,
/// obtener indicaciones para llegar mediante aplicaciones externas de mapas
/// y navegar al perfil público del profesional de salud dental (P-070).
class P014ClinicInfoScreen extends ConsumerStatefulWidget {
  final String? clinicId;
  final ClinicDetailModel? clinic;
  final bool? isDentistView;

  const P014ClinicInfoScreen({
    super.key,
    this.clinicId,
    this.clinic,
    this.isDentistView,
  });

  @override
  ConsumerState<P014ClinicInfoScreen> createState() => _P014ClinicInfoScreenState();
}

class _P014ClinicInfoScreenState extends ConsumerState<P014ClinicInfoScreen> {
  late final MapController _mapController;
  ClinicDetailModel? _clinic;
  bool _isLoading = false;
  String? _errorMessage;
  LatLng _clinicCoords = const LatLng(-9.9306, -76.2422);
  bool _isDentist = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _isDentist = widget.isDentistView ?? false;
    _checkRole();
    if (widget.clinic != null) {
      _clinic = widget.clinic;
      _clinicCoords = LatLng(_clinic!.latitude, _clinic!.longitude);
    } else {
      _loadClinicData();
    }
  }

  Future<void> _checkRole() async {
    if (widget.isDentistView != null) {
      if (mounted) setState(() => _isDentist = widget.isDentistView!);
      return;
    }
    final role = await TokenStorage().getUserRole();
    if (mounted && role != null) {
      final r = role.toUpperCase();
      setState(() {
        _isDentist = r == 'DENTIST' || r == 'ODONTOLOGO' || r == 'PROFESSIONAL';
      });
    }
  }

  Future<void> _loadClinicData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = AppointmentRepository();
      ClinicDetailModel clinic;
      if (widget.clinicId != null && widget.clinicId!.isNotEmpty) {
        clinic = await repo.getClinicById(widget.clinicId!);
      } else {
        clinic = await repo.getMyClinic();
      }

      if (mounted) {
        setState(() {
          _clinic = clinic;
          _clinicCoords = LatLng(clinic.latitude, clinic.longitude);
          _isLoading = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          try {
            _mapController.move(_clinicCoords, 16.0);
          } catch (_) {}
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'No se pudo cargar la información de la clínica.';
          _isLoading = false;
        });
      }
    }
  }

  void _zoomIn() {
    final currentZoom = _mapController.camera.zoom;
    if (currentZoom < 19.0) {
      _mapController.move(_mapController.camera.center, currentZoom + 1.0);
    }
  }

  void _zoomOut() {
    final currentZoom = _mapController.camera.zoom;
    if (currentZoom > 10.0) {
      _mapController.move(_mapController.camera.center, currentZoom - 1.0);
    }
  }

  void _recenter() {
    _mapController.move(_clinicCoords, 16.5);
  }

  Future<void> _openDirections() async {
    final lat = _clinicCoords.latitude;
    final lng = _clinicCoords.longitude;
    final clinicName = _clinic?.name ?? 'Clínica Dental';

    // 1. Intentar esquema geo: nativo en Android/iOS
    final geoUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng(${Uri.encodeComponent(clinicName)})');
    final webMapsUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');

    try {
      if (await canLaunchUrl(geoUri)) {
        await launchUrl(geoUri, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}

    try {
      await launchUrl(webMapsUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo abrir el mapa externo.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  /// Calcula el estado dinámico de atención (Abierto / Cerrado / Feriado)
  Map<String, dynamic> _computeAttentionStatus() {
    if (_clinic == null) {
      return {'text': 'Atención Profesional', 'isOpen': true, 'color': AppColors.patientSuccess};
    }

    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);

    // 1. Revisar si hoy coincide con feriado o excepción
    for (final spec in _clinic!.specialSchedules) {
      if (spec.specificDate == todayStr) {
        if (spec.isClosed) {
          final reason = (spec.reason != null && spec.reason!.isNotEmpty) ? spec.reason! : 'Feriado';
          return {
            'text': 'Cerrado por $reason',
            'subtext': 'Hoy no hay atención programada',
            'isOpen': false,
            'color': const Color(0xFFEF4444),
          };
        }
      }
    }

    // 2. Revisar horario semanal (ISO: 1 = Lunes, 7 = Domingo)
    final todayWeekday = now.weekday;
    final todaySchedules = _clinic!.schedules.where((s) => s.dayOfWeek == todayWeekday).toList();

    if (todaySchedules.isEmpty || todaySchedules.every((s) => s.isClosed)) {
      return {
        'text': 'Cerrado hoy',
        'subtext': 'Consulta los días de atención en tu agenda',
        'isOpen': false,
        'color': const Color(0xFF64748B),
      };
    }

    final activeSchedule = todaySchedules.firstWhere((s) => !s.isClosed, orElse: () => todaySchedules.first);
    final openStr = activeSchedule.openingTime ?? '09:00:00';
    final closeStr = activeSchedule.closingTime ?? '19:00:00';

    final openParts = openStr.split(':');
    final closeParts = closeStr.split(':');
    final openMinutes = int.parse(openParts[0]) * 60 + int.parse(openParts[1]);
    final closeMinutes = int.parse(closeParts[0]) * 60 + int.parse(closeParts[1]);
    final nowMinutes = now.hour * 60 + now.minute;

    final openFormatted = '${openParts[0]}:${openParts[1]}';
    final closeFormatted = '${closeParts[0]}:${closeParts[1]}';

    if (nowMinutes >= openMinutes && nowMinutes < closeMinutes) {
      return {
        'text': 'Abierto ahora',
        'subtext': 'Atención hasta las $closeFormatted hrs',
        'isOpen': true,
        'color': const Color(0xFF10B981),
      };
    } else if (nowMinutes < openMinutes) {
      return {
        'text': 'Cerrado ahora',
        'subtext': 'Abre hoy a las $openFormatted hrs',
        'isOpen': false,
        'color': const Color(0xFFF59E0B),
      };
    } else {
      return {
        'text': 'Cerrado ahora',
        'subtext': 'Cerró a las $closeFormatted hrs',
        'isOpen': false,
        'color': const Color(0xFF64748B),
      };
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final cardBg = AppColors.cardBg(context);
    final borderColor = AppColors.border(context);
    final textDark = AppColors.textPrimary(context);
    final textMuted = AppColors.textSecondary(context);
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    final clinicName = _clinic?.name ?? 'Clínica Dental';
    final clinicAddress = _clinic?.address ?? 'Huánuco, Perú';
    final clinicCity = _clinic != null && _clinic!.city.isNotEmpty
        ? (_clinic!.district.isNotEmpty ? '${_clinic!.district}, ${_clinic!.city}' : '${_clinic!.city}, Perú')
        : 'Huánuco, Perú';

    final status = _computeAttentionStatus();

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          key: const Key('p014_back_button'),
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 18,
            color: textDark,
          ),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/patient/dashboard');
            }
          },
        ),
        title: Text(
          'Información de la clínica',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        shape: Border(
          bottom: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.patientBluePrimary))
          : _errorMessage != null && _clinic == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.location_off_rounded, size: 48, color: textMuted),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        style: TextStyle(color: textDark, fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _loadClinicData,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reintentar'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.patientBluePrimary,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                )
              : Stack(
                  children: [
                    // 1. Mapa interactivo de OpenStreetMap
                    Positioned.fill(
                      child: isTest
                          ? Container(
                              key: const Key('p014_clinic_map'),
                              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                              child: Center(
                                child: Text(
                                  'Mapa: $clinicName',
                                  style: TextStyle(color: textDark),
                                ),
                              ),
                            )
                          : FlutterMap(
                              key: const Key('p014_clinic_map'),
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: _clinicCoords,
                                initialZoom: 16.0,
                                minZoom: 10.0,
                                maxZoom: 19.0,
                                interactionOptions: const InteractionOptions(
                                  flags: InteractiveFlag.all,
                                ),
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.dentiscan.frontend',
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: _clinicCoords,
                                      width: 220,
                                      height: 90,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // Tooltip Pill con el Nombre de la Clínica
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0F172A),
                                              borderRadius: BorderRadius.circular(10),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withValues(alpha: 0.3),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 3),
                                                ),
                                              ],
                                            ),
                                            child: Text(
                                              clinicName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          // Pin Circular Azul con borde blanco
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: AppColors.patientBluePrimary,
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 3),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: AppColors.patientBluePrimary.withValues(alpha: 0.5),
                                                  blurRadius: 10,
                                                  spreadRadius: 2,
                                                ),
                                              ],
                                            ),
                                            child: const Icon(
                                              Icons.local_hospital_rounded,
                                              size: 18,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                    ),

                    // 2. Controles de Zoom y Recentrado flotantes a la derecha
                    Positioned(
                      top: 16,
                      right: 16,
                      child: Column(
                        children: [
                          _buildFloatingMapButton(
                            key: const Key('p014_zoom_in_button'),
                            icon: Icons.add,
                            isDark: isDark,
                            onTap: _zoomIn,
                          ),
                          const SizedBox(height: 8),
                          _buildFloatingMapButton(
                            key: const Key('p014_zoom_out_button'),
                            icon: Icons.remove,
                            isDark: isDark,
                            onTap: _zoomOut,
                          ),
                          const SizedBox(height: 8),
                          _buildFloatingMapButton(
                            key: const Key('p014_recenter_button'),
                            icon: Icons.my_location,
                            isDark: isDark,
                            onTap: _recenter,
                          ),
                        ],
                      ),
                    ),

                    // 3. Tarjeta Inferior de Información y Acciones (Figma P-014 · 1984-48238)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                          border: Border(top: BorderSide(color: borderColor, width: 1)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.08),
                              blurRadius: 16,
                              offset: const Offset(0, -4),
                            ),
                          ],
                        ),
                        child: SafeArea(
                          top: false,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Handle indicator
                              Center(
                                child: Container(
                                  width: 36,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 14),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),

                              // Nombre de la clínica y badge de atención
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          clinicName,
                                          key: const Key('p014_clinic_name'),
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: textDark,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          clinicCity,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: textMuted,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Badge de estado de atención en tiempo real
                                  Container(
                                    key: const Key('p014_status_badge'),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: (status['color'] as Color).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: (status['color'] as Color).withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 7,
                                          height: 7,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: status['color'] as Color,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          status['text'] as String,
                                          style: TextStyle(
                                            color: status['color'] as Color,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 12),
                              Divider(color: borderColor, height: 1),
                              const SizedBox(height: 12),

                              // Fila de Dirección con Pin
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF0284C7).withValues(alpha: 0.2)
                                          : const Color(0xFFE0F2FE),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.location_on_rounded,
                                      size: 18,
                                      color: AppColors.patientBluePrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Dirección de atención',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: textMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          clinicAddress,
                                          key: const Key('p014_clinic_address'),
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: textDark,
                                          ),
                                        ),
                                        if (status['subtext'] != null) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            status['subtext'] as String,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: textMuted,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 16),

                              // Botones de Acción (Figma P-014):
                              // 1. Cómo llegar (Abre mapas externo)
                              // 2. Tu odontólogo / Ver profesional (Abre P-070, exclusivo rol PACIENTE)
                              Row(
                                children: [
                                  // Botón «Cómo llegar» (ocupa ancho completo si es odontólogo o 50% si es paciente)
                                  Expanded(
                                    child: SizedBox(
                                      height: 46,
                                      child: OutlinedButton.icon(
                                        key: const Key('p014_directions_button'),
                                        onPressed: _openDirections,
                                        icon: const Icon(Icons.directions_rounded, size: 18),
                                        label: const Text(
                                          'Cómo llegar',
                                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: isDark ? const Color(0xFF38BDF8) : AppColors.patientBluePrimary,
                                          side: BorderSide(
                                            color: isDark ? const Color(0xFF0284C7) : AppColors.patientBluePrimary,
                                            width: 1.2,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!_isDentist) ...[
                                    const SizedBox(width: 10),
                                    // Botón «Tu odontólogo/a» -> P-070 (Exclusivo paciente)
                                    Expanded(
                                      child: SizedBox(
                                        height: 46,
                                        child: ElevatedButton.icon(
                                          key: const Key('p014_view_dentist_button'),
                                          onPressed: () {
                                            context.push(
                                              '/patient/dentist-profile',
                                              extra: {
                                                'clinicId': _clinic?.id,
                                                'professionalId': _clinic?.professionalId,
                                                'isDentistPreview': false,
                                              },
                                            );
                                          },
                                          icon: const Icon(Icons.person_rounded, size: 18),
                                          label: const Text(
                                            'Tu odontólogo/a',
                                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.patientBluePrimary,
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildFloatingMapButton({
    required Key key,
    required IconData icon,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.1),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: 20,
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
          ),
        ),
      ),
    );
  }
}

