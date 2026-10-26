import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/registration/domain/geocoding_result.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';

class O029ClinicMapScreen extends ConsumerStatefulWidget {
  const O029ClinicMapScreen({super.key});

  @override
  ConsumerState<O029ClinicMapScreen> createState() => _O029ClinicMapScreenState();
}

class _O029ClinicMapScreenState extends ConsumerState<O029ClinicMapScreen> {
  late LatLng _currentLocation;
  late final MapController _mapController;
  late final BuiltInMapCachingProvider _cachingProvider;

  @override
  void initState() {
    super.initState();
    final state = ref.read(registrationControllerProvider);

    // Si ya existe una ubicación geocodificada o seleccionada previamente, se inicializa con ella
    final initialLat = state.geocodedLatitude ?? state.selectedLatitude;
    final initialLng = state.geocodedLongitude ?? state.selectedLongitude;
    _currentLocation = LatLng(initialLat, initialLng);
    _mapController = MapController();

    // Configuración de caché nativa de teselas (compatible con flutter_map 8.3)
    // Almacena hasta 500 MB y conserva frescura por 30 días para evitar descargas redundantes
    _cachingProvider = BuiltInMapCachingProvider.getOrCreateInstance(
      overrideFreshAge: const Duration(days: 30),
      maxCacheSize: 500 * 1024 * 1024,
    );
  }

  void _handleConfirm() {
    // Guarda explícitamente las coordenadas seleccionadas en Riverpod
    // SIN modificar la dirección textual escrita originalmente
    ref.read(registrationControllerProvider.notifier).confirmLocation(
          _currentLocation.latitude,
          _currentLocation.longitude,
        );
    context.pop();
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
    ref.read(registrationControllerProvider.notifier).selectCandidate(candidate);
    final target = LatLng(candidate.latitude, candidate.longitude);
    setState(() {
      _currentLocation = target;
    });
    _mapController.move(target, 17.0);
  }

  /// Muestra el modal interactivo para introducir coordenadas decimales GPS directamente
  void _showGpsInputDialog() {
    final latController = TextEditingController(text: _currentLocation.latitude.toStringAsFixed(6));
    final lngController = TextEditingController(text: _currentLocation.longitude.toStringAsFixed(6));
    String? errorMessage;

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.pin_drop, color: AppColors.primaryBlue, size: 24),
                  SizedBox(width: 8),
                  Text('Coordenadas GPS', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Introduce coordenadas decimales. El mapa se centrará directamente sin consultar Nominatim.',
                      style: TextStyle(fontSize: 12, color: AppColors.lightTextSecondary),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: latController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: InputDecoration(
                        labelText: 'Latitud',
                        hintText: 'Ej. -12.04637',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        helperText: 'Rango Perú: -18.5 a 0.2',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: lngController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      decoration: InputDecoration(
                        labelText: 'Longitud',
                        hintText: 'Ej. -77.04279',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        helperText: 'Rango Perú: -81.5 a -68.5',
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
                  child: const Text('Cancelar', style: TextStyle(color: AppColors.lightTextSecondary)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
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
                    ref.read(registrationControllerProvider.notifier).applyGpsCoordinates(lat, lng);
                    final newPos = LatLng(lat, lng);
                    setState(() {
                      _currentLocation = newPos;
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
    final state = ref.watch(registrationControllerProvider);

    // Escucha cambios en geocodificación para centrar la cámara cuando termine la búsqueda asíncrona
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

    final currentPrecision = state.geocodingCandidates.isNotEmpty
        ? state.geocodingCandidates.first.precision
        : GeocodingPrecision.approximate;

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
                ref
                    .read(registrationControllerProvider.notifier)
                    .updateSelectedCoordinates(point.latitude, point.longitude);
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
                // Optimización de rendimiento Android:
                // keepBuffer retiene teselas vistas para evitar parpadeos al hacer zoom
                keepBuffer: 3,
                panBuffer: 1,
                maxNativeZoom: 19,
                maxZoom: 19,
                minZoom: 12,
                tileDisplay: const TileDisplay.instantaneous(),
                tileUpdateTransformer:
                    TileUpdateTransformers.throttle(const Duration(milliseconds: 120)),
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _currentLocation,
                    width: 180,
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
                            state.clinicName.isNotEmpty ? state.clinicName : 'Consultorio Odontológico',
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
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: AppColors.lightTextPrimary),
                onPressed: () => context.pop(),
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
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: const Text(
                '© OpenStreetMap',
                style: TextStyle(fontSize: 10, color: AppColors.lightTextSecondary),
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
                if (state.isGeocoding)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryBlue),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Localizando dirección en el mapa...',
                            style: TextStyle(fontSize: 12, color: AppColors.lightTextPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Aviso de precisión y estado geográfico
                if (!state.isGeocoding && state.geocodingNotice != null)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: currentPrecision == GeocodingPrecision.district
                            ? const Color(0xFFFBBF24)
                            : (currentPrecision == GeocodingPrecision.gps
                                ? const Color(0xFF34D399)
                                : const Color(0xFF93C5FD)),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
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
                                  : AppColors.primaryBlue),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (state.geocodingCandidates.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text(
                                    '[${currentPrecision.name.toUpperCase()}] ${state.geocodingCandidates.first.precisionLabel}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: currentPrecision == GeocodingPrecision.district
                                          ? const Color(0xFFB45309)
                                          : AppColors.primaryBlue,
                                    ),
                                  ),
                                ),
                              Text(
                                state.geocodingNotice!,
                                style: const TextStyle(fontSize: 12, color: AppColors.lightTextPrimary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                // Selector de candidatos cuando la búsqueda devuelve opciones ambiguas
                if (!state.isGeocoding && state.geocodingCandidates.length > 1) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: state.geocodingCandidates.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final cand = state.geocodingCandidates[index];
                        final isSelected =
                            (_currentLocation.latitude - cand.latitude).abs() < 0.0001 &&
                            (_currentLocation.longitude - cand.longitude).abs() < 0.0001;
                        return ActionChip(
                          avatar: Icon(
                            cand.precision == GeocodingPrecision.district
                                ? Icons.location_city
                                : Icons.place,
                            size: 14,
                            color: isSelected ? Colors.white : AppColors.primaryBlue,
                          ),
                          label: Text(
                            cand.displayName.split(',').take(2).join(','),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? Colors.white : AppColors.lightTextPrimary,
                            ),
                          ),
                          backgroundColor: isSelected ? AppColors.primaryBlue : Colors.white,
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
                  icon: Icons.add,
                  tooltip: 'Acercar zoom',
                  onTap: _zoomIn,
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  icon: Icons.remove,
                  tooltip: 'Alejar zoom',
                  onTap: _zoomOut,
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  icon: Icons.my_location,
                  tooltip: 'Centrar en marcador',
                  onTap: _recenterToMarker,
                  iconColor: AppColors.primaryBlue,
                ),
                const SizedBox(height: 8),
                _buildMapActionButton(
                  icon: Icons.pin_drop,
                  tooltip: 'Ingresar coordenadas GPS',
                  onTap: _showGpsInputDialog,
                  iconColor: const Color(0xFF059669),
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
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 16,
                    offset: Offset(0, -4),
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
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        const Icon(Icons.location_on, color: AppColors.primaryBlue, size: 24),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.clinicName.isNotEmpty ? state.clinicName : 'Consultorio Odontológico',
                                style: const TextStyle(
                                  color: AppColors.lightTextPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Lat: ${_currentLocation.latitude.toStringAsFixed(5)}, Lng: ${_currentLocation.longitude.toStringAsFixed(5)}',
                                style: const TextStyle(
                                  color: AppColors.lightTextSecondary,
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                ),
                              ),
                              if (state.clinicAddress.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Referencia: ${state.clinicAddress}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.lightTextMuted,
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
                          icon: const Icon(Icons.edit_location_alt, color: AppColors.primaryBlue),
                          tooltip: 'Ingresar coordenadas GPS',
                          onPressed: _showGpsInputDialog,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Mensaje de instrucción
                    const Text(
                      'Toca el mapa o desplázate para posicionar la entrada exacta.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // "Confirmar Ubicación" Button
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _handleConfirm,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        child: const Text(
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
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color iconColor = AppColors.lightTextPrimary,
  }) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        icon: Icon(icon, size: 20, color: iconColor),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }
}
