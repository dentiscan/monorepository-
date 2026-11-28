import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'widgets/denti_scan_waves_painter.dart';

/// Pantalla Splash Animada Oficial V3 de DentiScan
/// Implementación nativa completa con Canvas, CustomPainter y Scheduler de animaciones
class DentiScanSplashScreen extends ConsumerStatefulWidget {
  const DentiScanSplashScreen({super.key});

  @override
  ConsumerState<DentiScanSplashScreen> createState() => _DentiScanSplashScreenState();
}

class _DentiScanSplashScreenState extends ConsumerState<DentiScanSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _waveController;
  late final AnimationController _beamController;
  late final AnimationController _haloController;
  late final AnimationController _dotsController;

  // Animaciones de entrada del Logo (0.8s, cubic-bezier(.2,.8,.3,1))
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoTranslateY;
  late final Animation<double> _logoScale;

  // Animaciones de entrada del Wordmark (0.85s, delay 0.1s, ease-out)
  late final Animation<double> _wordmarkOpacity;
  late final Animation<double> _wordmarkTranslateY;

  // Fade out para salida suave
  double _screenOpacity = 1.0;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    final isTest = TokenStorage.isTesting;

    // 1. Controlador de entrada de elementos principales (0 a 950ms)
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    _logoOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.842, curve: Cubic(0.2, 0.8, 0.3, 1.0)),
    );
    _logoTranslateY = Tween<double>(begin: 10.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.842, curve: Cubic(0.2, 0.8, 0.3, 1.0)),
      ),
    );
    _logoScale = Tween<double>(begin: 0.985, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.842, curve: Cubic(0.2, 0.8, 0.3, 1.0)),
      ),
    );

    _wordmarkOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.105, 1.0, curve: Curves.easeOut),
    );
    _wordmarkTranslateY = Tween<double>(begin: 8.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.105, 1.0, curve: Curves.easeOut),
      ),
    );

    // 2. Controlador de Olas armónicas (ciclo maestro exacto de 24.0s)
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );

    // 3. Controlador del Haz Cenital (respiración suave de 8.0s)
    _beamController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );

    // 4. Controlador del Halo suave de fondo (deriva de 12.0s)
    _haloController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );

    // 5. Controlador de los 3 puntos de carga (ciclo de 1.2s)
    _dotsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    if (!isTest) {
      _entranceController.forward();
      _waveController.repeat();
      _beamController.repeat();
      _haloController.repeat();
      _dotsController.repeat();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _checkSessionAndNavigate();
        }
      });
    } else {
      _entranceController.value = 1.0;
      _waveController.value = 0.0;
      _beamController.value = 0.0;
      _haloController.value = 0.0;
      _dotsController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _waveController.dispose();
    _beamController.dispose();
    _haloController.dispose();
    _dotsController.dispose();
    super.dispose();
  }

  /// Verificación real de sesión y navegación con transición suave
  Future<void> _checkSessionAndNavigate() async {
    if (TokenStorage.isTesting) return;

    String targetRoute = '/';
    try {
      final tokenStorage = TokenStorage();
      final token = await tokenStorage.getAccessToken();
      final role = await tokenStorage.getUserRole();
      final userId = await tokenStorage.getUserId();

      if (token != null && token.trim().isNotEmpty) {
        final restored = await ref.read(authControllerProvider.notifier).restoreSession();
        if (!restored) {
          ref.read(themeModeProvider.notifier).resetToPublicTheme();
          targetRoute = '/';
        } else {
          final authState = ref.read(authControllerProvider);
          final freshUid = (authState.userData?['user'] as Map?)?['id']?.toString() ?? userId;
          final freshRole = authState.userRole ?? role;

          if (freshUid != null && freshUid.isNotEmpty) {
            final localPrefs = await tokenStorage.getPreferencesLocal(userId: freshUid);
            final savedTheme = localPrefs['theme_mode']?.toString();
            await ref.read(themeModeProvider.notifier).loadUserTheme(freshUid, directThemeMode: savedTheme);
          }

          if (freshRole == 'DENTIST') {
            try {
              await ref.read(subscriptionControllerProvider.notifier).fetchStatus(force: true, userId: freshUid);
              final subState = ref.read(subscriptionControllerProvider);
              if (subState.isExpired) {
                targetRoute = '/subscription/expired';
              } else {
                O005ClinicDashboardScreen.fromExpiredScreen = false;
                targetRoute = '/dashboard';
              }
            } catch (_) {
              targetRoute = '/dashboard';
            }
          } else if (freshRole == 'PATIENT') {
            targetRoute = '/patient/dashboard';
          } else {
            targetRoute = '/';
          }
        }
      } else {
        ref.read(themeModeProvider.notifier).resetToPublicTheme();
        targetRoute = '/';
      }
    } catch (e) {
      debugPrint('[SPLASH_V3] Error consultando estado de sesión: $e');
      ref.read(themeModeProvider.notifier).resetToPublicTheme();
      targetRoute = '/';
    }

    if (targetRoute == '/') {
      ref.read(themeModeProvider.notifier).resetToPublicTheme();
    }

    debugPrint('[SPLASH_V3] Primer frame renderizado, verificando sesión y exhibiendo Splash V3');
    // Duración de exhibición mínima de alta gama (~3.6s desde el primer frame)
    await Future.delayed(const Duration(milliseconds: 3600));
    if (!mounted || _hasNavigated) return;

    debugPrint('[SPLASH_V3] Iniciando fade-out hacia $targetRoute');
    // Fade-out suave de 260ms antes de la navegación
    setState(() {
      _screenOpacity = 0.0;
    });

    await Future.delayed(const Duration(milliseconds: 260));
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;

    context.go(targetRoute);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final reduceMotion = media.disableAnimations;

    // Diagnóstico de animaciones en primer build (imprime una sola vez)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hasNavigated) {
        debugPrint('[SPLASH_V3] reduceMotion=$reduceMotion | '
            'TickerMode=${TickerMode.valuesOf(context)} | '
            'waveCtrl.isAnimating=${_waveController.isAnimating}');
      }
    });

    final screenWidth = size.width;
    final screenHeight = size.height;

    // Dimensiones y posiciones fieles al diseño V3 (1080x1920)
    final logoWidth = screenWidth * 0.3704;
    final logoTop = screenHeight * 0.2995;

    final wordmarkWidth = screenWidth * 0.6667;
    final wordmarkTop = screenHeight * 0.5406;

    final dotsTop = screenHeight * 0.655;
    final waveHeight = screenHeight * 0.364583; // 700 / 1920

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: _screenOpacity,
      curve: Curves.easeOut,
      child: Scaffold(
        backgroundColor: const Color(0xFF010B1A), // Fondo dark base
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Fondo degradado azul marino profundo (GPU nativo + textura 1080x1920 FilterQuality.high)
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.0, -0.95), // Iluminación cenital superior
                    radius: 1.30,
                    colors: [
                      Color(0xFF112D3E), // Petróleo cian profundo V3
                      Color(0xFF0A1F2D), // Azul petróleo intermedio
                      Color(0xFF051321), // Azul marino transición
                      Color(0xFF010B1A), // Azul marino profundo base (#010B1A)
                    ],
                    stops: [0.0, 0.35, 0.65, 1.0],
                  ),
                ),
                child: Image.asset(
                  'assets/splash/fondo_oscuro_degradado_1080x1920.png',
                  fit: BoxFit.fill,
                  width: screenWidth,
                  height: screenHeight,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),

            // 2. Haz cenital con respiración suave (0.90 <-> 1.00 en 8 segundos)
            // PNG con canal alfa matemático limpio (sin bordes oscuros ni cortes rectangulares)
            AnimatedBuilder(
              animation: _beamController,
              builder: (context, child) {
                final double beamOpacity;
                if (reduceMotion) {
                  beamOpacity = 0.95;
                } else {
                  final s = math.sin(2 * math.pi * _beamController.value);
                  beamOpacity = 0.90 + 0.10 * (0.5 + 0.5 * s);
                }
                return Opacity(
                  opacity: beamOpacity.clamp(0.0, 1.0),
                  child: child,
                );
              },
              child: Image.asset(
                'assets/splash/haz_luz_superior_TRANSPARENTE.png',
                fit: BoxFit.fill,
                width: screenWidth,
                height: screenHeight,
                filterQuality: FilterQuality.high,
              ),
            ),

            // 3. Zona de Olas anclada al borde inferior (36.46% de altura)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: waveHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Halo suave de fondo con deriva sutil (12 segundos)
                  AnimatedBuilder(
                    animation: _haloController,
                    builder: (context, child) {
                      final double driftX;
                      final double haloOpacity;
                      if (reduceMotion) {
                        driftX = 0.0;
                        haloOpacity = 0.12;
                      } else {
                        final s = math.sin(2 * math.pi * _haloController.value);
                        driftX = s * (screenWidth * 0.015);
                        haloOpacity = 0.12 + 0.03 * s; // 0.09 a 0.15 sutil
                      }
                      return Transform.translate(
                        offset: Offset(driftX, 0),
                        child: Opacity(
                          opacity: haloOpacity.clamp(0.0, 1.0),
                          child: child,
                        ),
                      );
                    },
                    child: Image.asset(
                      'assets/splash/aurora_halo_suave.png',
                      fit: BoxFit.fill,
                      width: screenWidth,
                      height: waveHeight,
                      filterQuality: FilterQuality.high,
                    ),
                  ),

                  // 3 Olas independientes, resplandores y partículas (Canvas nativo 60 FPS)
                  AnimatedBuilder(
                    animation: _waveController,
                    builder: (context, _) {
                      final double time = reduceMotion
                          ? 0.0
                          : _waveController.value * 24.0;
                      return CustomPaint(
                        size: Size(screenWidth, waveHeight),
                        painter: DentiScanWavesPainter(t: time),
                      );
                    },
                  ),
                ],
              ),
            ),

            // 4. Logotipo Original DentiScan (top: 29.95%, width: 37.04%)
            // Coordenadas con alineación entera para máxima nitidez de píxeles
            Positioned(
              top: logoTop.roundToDouble(),
              left: ((screenWidth - logoWidth) / 2).roundToDouble(),
              width: logoWidth.roundToDouble(),
              child: AnimatedBuilder(
                animation: _entranceController,
                builder: (context, child) {
                  final opacity = reduceMotion ? 1.0 : _logoOpacity.value;
                  final translateY = reduceMotion ? 0.0 : _logoTranslateY.value;
                  final scale = reduceMotion ? 1.0 : _logoScale.value;

                  Widget content = child!;
                  if (scale != 1.0) {
                    content = Transform.scale(scale: scale, child: content);
                  }
                  if (translateY != 0.0) {
                    content = Transform.translate(
                      offset: Offset(0, translateY),
                      child: content,
                    );
                  }
                  if (opacity < 1.0) {
                    content = Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: content,
                    );
                  }
                  return content;
                },
                child: Image.asset(
                  'assets/splash/logo_dentiscan_transparente.png',
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),

            // 5. Nombre / Wordmark Original DentiScan (top: 54.06%, width: 66.67%)
            Positioned(
              top: wordmarkTop.roundToDouble(),
              left: ((screenWidth - wordmarkWidth) / 2).roundToDouble(),
              width: wordmarkWidth.roundToDouble(),
              child: AnimatedBuilder(
                animation: _entranceController,
                builder: (context, child) {
                  final opacity = reduceMotion ? 1.0 : _wordmarkOpacity.value;
                  final translateY =
                      reduceMotion ? 0.0 : _wordmarkTranslateY.value;

                  Widget content = child!;
                  if (translateY != 0.0) {
                    content = Transform.translate(
                      offset: Offset(0, translateY),
                      child: content,
                    );
                  }
                  if (opacity < 1.0) {
                    content = Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: content,
                    );
                  }
                  return content;
                },
                child: Image.asset(
                  'assets/splash/texto_dentiscan_transparente.png',
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                ),
              ),
            ),

            // 6. Loading dots secuenciales cian (top: 65.5%)
            Positioned(
              top: dotsTop,
              left: 0,
              right: 0,
              child: Center(
                child: _LoadingDots(
                  controller: _dotsController,
                  reduceMotion: reduceMotion,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Widget para los 3 puntos de carga secuenciales con resplandor cian
class _LoadingDots extends StatelessWidget {
  final AnimationController controller;
  final bool reduceMotion;

  const _LoadingDots({
    required this.controller,
    required this.reduceMotion,
  });

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (index) {
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 5),
            width: 9,
            height: 9,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFF25EDEB),
            ),
          );
        }),
      );
    }

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final double baseVal = controller.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDot((baseVal - 0.0) % 1.0),
            const SizedBox(width: 10),
            _buildDot((baseVal - (0.4 / 1.2)) % 1.0),
            const SizedBox(width: 10),
            _buildDot((baseVal - (0.8 / 1.2)) % 1.0),
          ],
        );
      },
    );
  }

  Widget _buildDot(double rawProgress) {
    final double p = (rawProgress % 1.0 + 1.0) % 1.0;

    double opacity;
    double scale;
    double glow;

    // Keyframes idénticos a styles.css (@keyframes loading-dot):
    // 0%, 100%: opacity .22, scale .8, box-shadow: none
    // 35%: opacity 1, scale 1.15, box-shadow: 0 0 15px #05f7ffbb
    // 65%: opacity .45, scale .93
    if (p <= 0.35) {
      final t = p / 0.35;
      opacity = 0.22 + (1.0 - 0.22) * t;
      scale = 0.8 + (1.15 - 0.8) * t;
      glow = t;
    } else if (p <= 0.65) {
      final t = (p - 0.35) / 0.30;
      opacity = 1.0 + (0.45 - 1.0) * t;
      scale = 1.15 + (0.93 - 1.15) * t;
      glow = 1.0 - t;
    } else {
      final t = (p - 0.65) / 0.35;
      opacity = 0.45 + (0.22 - 0.45) * t;
      scale = 0.93 + (0.8 - 0.93) * t;
      glow = 0.0;
    }

    return Transform.scale(
      scale: scale,
      child: Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF25EDEB).withValues(alpha: opacity.clamp(0.0, 1.0)),
          boxShadow: glow > 0.05
              ? [
                  BoxShadow(
                    color: const Color(0xBB05F7FF).withValues(
                      alpha: (0.73 * glow).clamp(0.0, 1.0),
                    ),
                    blurRadius: 15.0 * glow,
                    spreadRadius: 1.0 * glow,
                  ),
                ]
              : null,
        ),
      ),
    );
  }
}
