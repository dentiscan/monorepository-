import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/registration/data/geocoding_service.dart';
import 'package:frontend/features/registration/domain/geocoding_result.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';

/// Pantalla reutilizable de selección de ubicación geográfica mediante OpenStreetMap.
/// Funciona tanto para el Registro Odontológico original como para la edición de clínica
/// desde Ajustes -> Configuración de Clínica (O-103).
class O029ClinicMapScreen extends ConsumerStatefulWidget {
  final bool isEditMode;
  final String? clinicId;
  final String? clinicName;
  final String? initialAddress;
  final double? initialLatitude;
  final double? initialLongitude;
  final AppointmentRepository? repository;
  final Future<void> Function(double lat, double lng, String address)? onConfirmLocation;

  const O029ClinicMapScreen({
    super.key,
    this.isEditMode = false,
    this.clinicId,
    this.clinicName,
    this.initialAddress,
    this.initialLatitude,
    this.initialLongitude,
    this.repository,
    this.onConfirmLocation,
  });

  @override
  ConsumerState<O029ClinicMapScreen> createState() => _O029ClinicMapScreenState();
}

class _O029ClinicMapScreenState extends ConsumerState<O029ClinicMapScreen> {
  late LatLng _currentLocation;
  late final MapController _mapController;
  BuiltInMapCachingProvider? _cachingProvider;

  bool _isSaving = false;
  bool _isSearchingAddress = false;
  String? _customNotice;
  List<GeocodingResult> _customCandidates = [];
  String _effectiveAddress = '';
  String _effectiveClinicName = '';

  @override
  void initState() {
    super.initState();
    _mapController = MapController();

    if (widget.isEditMode) {
      final initialLat = widget.initialLatitude ?? -9.9306;
      final initialLng = widget.initialLongitude ?? -76.2422;
      _currentLocation = LatLng(initialLat, initialLng);
      _effectiveAddress = widget.initialAddress ?? '';
      _effectiveClinicName = widget.clinicName ?? 'Consultorio Odontológico';

      if (widget.initialAddress != null && widget.initialAddress!.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _searchInitialAddress(widget.initialAddress!);
        });
      }
    } else {
      final state = ref.read(registrationControllerProvider);
      final initialLat = state.geocodedLatitude ?? state.selectedLatitude;
      final initialLng = state.geocodedLongitude ?? state.selectedLongitude;
      _currentLocation = LatLng(initialLat, initialLng);
      _effectiveAddress = state.clinicAddress;
      _effectiveClinicName = state.clinicName.isNotEmpty ? state.clinicName : 'Consultorio Odontológico';
    }

    // Configuración de caché nativa de teselas con fallback seguro
    try {
      _cachingProvider = BuiltInMapCachingProvider.getOrCreateInstance(
        overrideFreshAge: const Duration(days: 30),
        maxCacheSize: 500 * 1024 * 1024,
      );
    } catch (_) {
      _cachingProvider = null;
    }
  }

  Future<void> _searchInitialAddress(String address) async {
    final clean = address.trim();
    if (clean.isEmpty) return;

    final directGps = GeocodingService.tryParseGpsCoordinates(clean);
    if (directGps != null) {
      final lat = directGps.$1;
      final lng = directGps.$2;
      final newPos = LatLng(lat, lng);
      if (!mounted) return;
      setState(() {
        _currentLocation = newPos;
        _isSearchingAddress = false;
        _customNotice = 'Coordenadas GPS aplicadas (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}). Confirma en el mapa.';
        _customCandidates = [];
      });
      _mapController.move(newPos, 17.0);
      return;
    }

    setState(() {
      _isSearchingAddress = true;
      _customNotice = null;
    });

    try {
      final service = GeocodingService();
      final results = await service.searchAddress(clean);
      if (!mounted) return;

      if (results.isNotEmpty) {
        final top = results.first;
        final target = LatLng(top.latitude, top.longitude);
        setState(() {
          _isSearchingAddress = false;
          _currentLocation = target;
          _customCandidates = results;
          _customNotice = 'Ubicación encontrada para "$clean". Puedes afinar el marcador en la entrada.';
        });
        _mapController.move(target, 17.0);
      } else {
        setState(() {
          _isSearchingAddress = false;
          _customNotice = 'No se encontraron coincidencias para "$clean". Se conserva la ubicación guardada. Puedes ajustar el marcador manualmente.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSearchingAddress = false;
        _customNotice = 'Servicio de búsqueda no disponible temporalmente. Se conserva la ubicación guardada. Puedes ajustar el marcador manualmente.';
      });
    }
  }

  void _popScreen([dynamic result]) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop(result);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _handleConfirm() async {
    if (widget.isEditMode) {
      setState(() => _isSaving = true);
      try {
        final repo = widget.repository ?? AppointmentRepository();
        await repo.updateMyClinicSettings(
          latitude: _currentLocation.latitude,
          longitude: _currentLocation.longitude,
          address: _effectiveAddress.isNotEmpty ? _effectiveAddress : null,
        );

        if (widget.onConfirmLocation != null) {
          await widget.onConfirmLocation!(
            _currentLocation.latitude,
            _currentLocation.longitude,
            _effectiveAddress,
          );
        }

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ubicación confirmada y guardada exitosamente.'),
            backgroundColor: Color(0xFF16A34A),
          ),
        );

        _popScreen({
          'confirmed': true,
          'latitude': _currentLocation.latitude,
          'longitude': _currentLocation.longitude,
          'address': _effectiveAddress,
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar la ubicación: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
      return;
    }

    // Modo registro odontológico
    ref.read(registrationControllerProvider.notifier).confirmLocation(
          _currentLocation.latitude,
          _currentLocation.longitude,
        );
    _popScreen({
      'confirmed': true,
      'latitude': _currentLocation.latitude,
      'longitude': _currentLocation.longitude,
    });
  }

  void _recenterToMarker() {
    _mapController.move(_currentLocation, 17.0);
  }

  void _zoomIn() {
    final currentZoom = _mapController.camera.zoom;
    if (currentZoom < 19.0) {
      _mapController.move(_mapController.camera.center, currentZoom + 1.0);
    }
  }

  void _zoomOut() {
    final currentZoom = _mapController.camera.zoom;
    if (currentZoom > 12.0) {
      _mapController.move(_mapController.camera.center, currentZoom - 1.0);
    }
  }

  void _selectCandidate(GeocodingResult candidate) {
    if (!widget.isEditMode) {
      ref.read(registrationControllerProvider.notifier).selectCandidate(candidate);
    }
    final target = LatLng(candidate.latitude, candidate.longitude);
    setState(() {
      _currentLocation = target;
    });
    _mapController.move(target, 17.0);
  }

  /// Muestra el modal interactivo para introducir coordenadas decimales GPS directamente
  void _showGpsInputDialog() {
    final isDark = AppColors.isDark(context);
    final latController = TextEditingController(text: _currentLocation.latitude.toStringAsFixed(6));
    final lngController = TextEditingController(text: _currentLocation.longitude.toStringAsFixed(6));
    String? errorMessage;

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Icon(Icons.pin_drop, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue, size: 24),
                  const SizedBox(width: 8),
                  Text('Coordenadas GPS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary)),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Introduce coordenadas decimales. El mapa se centrará directamente sin consultar Nominatim.',
                      style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: latController,
                      style: TextStyle(color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: InputDecoration(
                        labelText: 'Latitud',
                        labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : null),
                        hintText: 'Ej. -12.04637',
                        hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                        helperText: 'Rango Perú: -18.5 a 0.2',
                        helperStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: lngController,
                      style: TextStyle(color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: InputDecoration(
                        labelText: 'Longitud',
                        labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : null),
                        hintText: 'Ej. -77.04279',
                        hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                        helperText: 'Rango Perú: -81.5 a -68.5',
                        helperStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : null),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                      ),
                    ),
                    if (errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorMessage!,
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('Cancelar', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () {
                    final lat = double.tryParse(latController.text.trim());
                    final lng = double.tryParse(lngController.text.trim());
                    if (lat == null || lng == null) {
                      setDialogState(() {
                        errorMessage = 'Ingresa números decimales válidos para latitud y longitud.';
                      });
                      return;
                    }
                    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) {
                      setDialogState(() {
                        errorMessage = 'Coordenadas fuera de rango global (-90 a 90, -180 a 180).';
                      });
                      return;
                    }

                    Navigator.of(ctx).pop();
                    if (!widget.isEditMode) {
                      ref.read(registrationControllerProvider.notifier).applyGpsCoordinates(lat, lng);
                    }
                    final newPos = LatLng(lat, lng);
                    setState(() {
                      _currentLocation = newPos;
                      if (widget.isEditMode) {
                        _customNotice = 'Coordenadas GPS aplicadas (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}). Confirma en el mapa.';
                      }
                    });
                    _mapController.move(newPos, 17.0);
                  },
                  child: const Text('Aplicar Coordenadas'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final regState = ref.watch(registrationControllerProvider);

    // Escucha cambios en geocodificación para el modo registro
    if (!widget.isEditMode) {
      ref.listen(registrationControllerProvider, (previous, next) {
        if (previous?.isGeocoding == true && !next.isGeocoding) {
          if (next.geocodedLatitude != null && next.geocodedLongitude != null) {
            final target = LatLng(next.geocodedLatitude!, next.geocodedLongitude!);
            setState(() {
              _currentLocation = target;
            });
            _mapController.move(target, 17.0);
          }
        }
      });
    }

    final isSearching = widget.isEditMode ? _isSearchingAddress : regState.isGeocoding;
    final noticeText = widget.isEditMode ? _customNotice : regState.geocodingNotice;
    final candidatesList = widget.isEditMode ? _customCandidates : regState.geocodingCandidates;

    final currentPrecision = candidatesList.isNotEmpty
        ? candidatesList.first.precision
        : GeocodingPrecision.approximate;

    final clinicDisplayName = widget.isEditMode
        ? (_effectiveClinicName.isNotEmpty ? _effectiveClinicName : 'Consultorio Odontológico')
        : (regState.clinicName.isNotEmpty ? regState.clinicName : 'Consultorio Odontológico');

    final displayAddress = widget.isEditMode ? _effectiveAddress : regState.clinicAddress;

    return Scaffold(
      body: Stack(
        children: [
          // 1. Interactive Flutter Map optimizado para Android y Web
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentLocation,
              initialZoom: 16.5,
              minZoom: 12.0,
              maxZoom: 19.0,
              onTap: (_, point) {
                setState(() {
                  _currentLocation = point;
                });
                if (!widget.isEditMode) {
                  ref
                      .read(registrationControllerProvider.notifier)
                      .updateSelectedCoordinates(point.latitude, point.longitude);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.dentiscan.frontend',
                tileProvider: NetworkTileProvider(
                  headers: {
                    'User-Agent':
                        'DentiScan/1.0 (academic-thesis; contact@dentiscan.pe; com.dentiscan.frontend)',
                  },
                  cachingProvider: _cachingProvider,
                  abortObsoleteRequests: true,
                ),
                keepBuffer: 4,
                panBuffer: 2,
                maxNativeZoom: 19,
                maxZoom: 19,
                minZoom: 12,
                tileDisplay: const TileDisplay.fadeIn(duration: Duration(milliseconds: 150)),
                tileUpdateTransformer:
                    TileUpdateTransformers.throttle(const Duration(milliseconds: 100)),
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _currentLocation,
                    width: 200,
                    height: 84,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Tooltip Pill matching Figma
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Text(
                            clinicDisplayName,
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
                        // Circular Blue Pin with ripple
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryBlue.withValues(alpha: 0.45),
                                blurRadius: 10,
                                spreadRadius: 3,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.location_on,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 2. Floating Circular Back Button
          Positioned(
            top: 48,
            left: 20,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isDark ? AppColors.figmaDarkCard : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: isDark ? AppColors.figmaDarkBorder : Colors.transparent),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                key: const Key('clinic_map_back_button'),
                icon: Icon(Icons.arrow_back_ios_new, size: 18, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                onPressed: () => _popScreen(),
              ),
            ),
          ),

          // 3. Attribution bar for OpenStreetMap
          Positioned(
            top: 54,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (isDark ? AppColors.figmaDarkCard : Colors.white).withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: isDark ? AppColors.figmaDarkBorder : Colors.transparent),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Text(
                '© OpenStreetMap',
                style: TextStyle(fontSize: 10, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary),
              ),
            ),
          ),

          // 4. Panel superior de estado de geocodificación y desambiguación
          Positioned(
            top: 104,
            left: 20,
            right: 20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Banner de búsqueda en progreso
                if (isSearching)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkCard : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isDark ? AppColors.figmaDarkBorder : Colors.transparent),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.1),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Localizando dirección en el mapa...',
                            style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Aviso de precisión y estado geográfico
                if (!isSearching && noticeText != null)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: (isDark ? AppColors.figmaDarkCard : Colors.white).withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: currentPrecision == GeocodingPrecision.district
                            ? (isDark ? const Color(0xFFD97706) : const Color(0xFFFBBF24))
                            : (currentPrecision == GeocodingPrecision.gps
                                ? (isDark ? const Color(0xFF059669) : const Color(0xFF34D399))
                                : (isDark ? AppColors.figmaDarkPrimary : const Color(0xFF93C5FD))),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.08),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          currentPrecision == GeocodingPrecision.district
                              ? Icons.location_city
                              : (currentPrecision == GeocodingPrecision.gps
                                  ? Icons.gps_fixed
                                  : Icons.info_outline),
                          color: currentPrecision == GeocodingPrecision.district
                              ? const Color(0xFFD97706)
                              : (currentPrecision == GeocodingPrecision.gps
                                  ? const Color(0xFF059669)
                                  : (isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue)),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (candidatesList.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text(
                                    '[${currentPrecision.name.toUpperCase()}] ${candidatesList.first.precisionLabel}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: currentPrecision == GeocodingPrecision.district
                                          ? (isDark ? const Color(0xFFF59E0B) : const Color(0xFFB45309))
                                          : (isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                                    ),
                                  ),
                                ),
                              Text(
                                noticeText,
                                style: TextStyle(fontSize: 12, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                // Selector de candidatos cuando la búsqueda devuelve opciones ambiguas
                if (!isSearching && candidatesList.length > 1) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: candidatesList.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final cand = candidatesList[index];
                        final isSelected =
                            (_currentLocation.latitude - cand.latitude).abs() < 0.0001 &&
                            (_currentLocation.longitude - cand.longitude).abs() < 0.0001;
                        return ActionChip(
                          avatar: Icon(
                            cand.precision == GeocodingPrecision.district
                                ? Icons.location_city
                                : Icons.place,
                            size: 14,
                            color: isSelected ? Colors.white : (isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                          ),
                          label: Text(
                            cand.displayName.split(',').take(2).join(','),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? Colors.white : (isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                            ),
                          ),
                          backgroundColor: isSelected
                              ? (isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue)
                              : (isDark ? AppColors.figmaDarkCard : Colors.white),
                          side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                          elevation: 2,
                          onPressed: () => _selectCandidate(cand),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 5. Botones flotantes de Zoom, Recentrado y Coordenadas GPS en la derecha
          Positioned(
            right: 20,
            bottom: 240,
            child: Column(
              children: [
                _buildMapActionButton(
                  key: const Key('clinic_map_zoom_in_btn'),
                  icon: Icons.add,
                  tooltip: 'Acercar zoom',
                  onTap: _zoomIn,
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  key: const Key('clinic_map_zoom_out_btn'),
                  icon: Icons.remove,
                  tooltip: 'Alejar zoom',
                  onTap: _zoomOut,
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  key: const Key('clinic_map_recenter_btn'),
                  icon: Icons.my_location,
                  tooltip: 'Centrar en marcador',
                  onTap: _recenterToMarker,
                  iconColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                  isDark: isDark,
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  key: const Key('clinic_map_gps_input_btn'),
                  icon: Icons.pin_drop,
                  tooltip: 'Ingresar coordenadas GPS',
                  onTap: _showGpsInputDialog,
                  iconColor: const Color(0xFF059669),
                  isDark: isDark,
                ),
              ],
            ),
          ),

          // 6. Bottom Sheet Modal con confirmación explícita
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              decoration: BoxDecoration(
                color: isDark ? AppColors.figmaDarkCard : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: isDark ? AppColors.figmaDarkBorder : Colors.transparent)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Drag handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        Icon(Icons.location_on, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue, size: 24),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                clinicDisplayName,
                                style: TextStyle(
                                  color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Lat: ${_currentLocation.latitude.toStringAsFixed(5)}, Lng: ${_currentLocation.longitude.toStringAsFixed(5)}',
                                style: TextStyle(
                                  color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              if (displayAddress.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Referencia: $displayAddress',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextMuted,
                                    fontSize: 11,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        // Botón de acceso rápido a GPS
                        IconButton(
                          icon: Icon(Icons.edit_location_alt, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                          tooltip: 'Ingresar coordenadas GPS',
                          onPressed: _showGpsInputDialog,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Mensaje de instrucción
                    Text(
                      'Toca el mapa o desplázate para posicionar la entrada exacta.',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // "Confirmar Ubicación" Button
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        key: const Key('confirm_location_button'),
                        onPressed: _isSaving ? null : _handleConfirm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                              )
                            : const Text(
                                'Confirmar Ubicación',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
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

  Widget _buildMapActionButton({
    Key? key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? iconColor,
    bool isDark = false,
  }) {
    return Container(
      key: key,
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: isDark ? AppColors.figmaDarkCard : Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: isDark ? AppColors.figmaDarkBorder : Colors.transparent),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        icon: Icon(icon, size: 20, color: iconColor ?? (isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary)),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }
}
