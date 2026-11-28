import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../domain/models/intraoral_photo_adjustment_model.dart';

/// Utilidad de transformación y recorte geométrico de alta precisión para fotografías intraorales.
/// Garantiza que la imagen resultante coincida exactamente con lo encuadrado por el paciente en la guía fija.
class IntraoralImageTransformer {
  /// Override opcional para pruebas de widgets en FakeAsync sin bloquear rasterizado nativo
  static Future<File> Function({
    required ui.Image sourceImage,
    required Rect cropRect,
    required String targetPath,
  })? cropAndSaveImageOverride;

  /// Carga y decodifica una imagen en memoria mediante el motor gráfico nativo de Flutter
  static Future<ui.Image> loadUiImage(File file) async {
    final bytes = await file.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Calcula la escala base mínima para que la fotografía cubra completamente la zona de análisis
  /// sin dejar bandas negras ni espacios vacíos.
  static double calculateMinScale({
    required int imageWidth,
    required int imageHeight,
    required Size viewportSize,
    required Rect guideProportions,
  }) {
    if (imageWidth <= 0 || imageHeight <= 0) return 1.0;

    final guideHeight =
        viewportSize.height * (guideProportions.bottom - guideProportions.top);
    final scaleForWidth = viewportSize.width / imageWidth;
    final scaleForGuideHeight = guideHeight / imageHeight;

    return math.max(scaleForWidth, scaleForGuideHeight);
  }

  /// Limita los desplazamientos horizontales y verticales para que la imagen no salga
  /// de la zona útil de la guía anatómica fija.
  static Offset clampOffset({
    required Offset offset,
    required double scale,
    required int imageWidth,
    required int imageHeight,
    required Size viewportSize,
    required Rect guideProportions,
  }) {
    final scaledW = imageWidth * scale;
    final scaledH = imageHeight * scale;

    final guideTop = viewportSize.height * guideProportions.top;
    final guideBottom = viewportSize.height * guideProportions.bottom;

    // Límite horizontal: la imagen debe cubrir todo el ancho del visor
    final double maxDx = math.max(0.0, (scaledW - viewportSize.width) / 2.0);
    final double minDx = -maxDx;

    // Límite vertical: la imagen debe cubrir la franja comprendida entre guideTop y guideBottom
    final double baseTop = (viewportSize.height - scaledH) / 2.0;
    final double maxDy = guideTop - baseTop;
    final double minDy = guideBottom - baseTop - scaledH;

    final double clampedX = offset.dx.clamp(minDx, maxDx);
    final double clampedY = (minDy <= maxDy)
        ? offset.dy.clamp(minDy, maxDy)
        : (guideTop + guideBottom) / 2.0 - (baseTop + scaledH / 2.0);

    return Offset(clampedX, clampedY);
  }

  /// Recorta y exporta una región rectangular a archivo PNG
  static Future<File> cropAndSaveImage({
    required ui.Image sourceImage,
    required Rect cropRect,
    required String targetPath,
  }) async {
    if (cropAndSaveImageOverride != null) {
      return cropAndSaveImageOverride!(
        sourceImage: sourceImage,
        cropRect: cropRect,
        targetPath: targetPath,
      );
    }
    final w = math.max(1, cropRect.width.round());
    final h = math.max(1, cropRect.height.round());

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    );

    canvas.drawImageRect(
      sourceImage,
      cropRect,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..filterQuality = ui.FilterQuality.high,
    );

    final picture = recorder.endRecording();
    final croppedUi = await picture.toImage(w, h);
    final byteData = await croppedUi.toByteData(format: ui.ImageByteFormat.png);

    if (byteData == null) {
      throw Exception(
        'No se pudo codificar la imagen recortada en formato PNG.',
      );
    }

    final file = File(targetPath);
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    return file;
  }

  /// Recorta una fotografía capturada con la cámara nativa para extraer exclusivamente
  /// la FRANJA ROJA bucal delimitada entre la línea roja superior y la inferior.
  /// Descarta frente, ojos, nariz, mentón excesivo, cuello y fondo fuera de las guías rojas.
  /// Ancho completo del visor y altura restringida únicamente por la franja roja.
  static Future<File> cropCameraCapture({
    required File photoFile,
    required int step,
    Size viewportSize = const Size(360, 480),
    String? targetPath,
  }) async {
    final uiImage = await loadUiImage(photoFile);
    final origW = uiImage.width;
    final origH = uiImage.height;

    final targetAspect = viewportSize.width / viewportSize.height;
    final sensorAspect = origW / origH;

    final double baseLeft;
    final double baseTop;
    final double baseW;
    final double baseH;

    if (sensorAspect <= targetAspect) {
      // Sensor más alto que el visor (ej. portrait 9:16 frente a marco 3:4)
      // Se mantiene el 100% del ancho y se descarta el exceso vertical superior e inferior
      final visibleOrigH = origW / targetAspect;
      baseLeft = 0.0;
      baseTop = ((origH - visibleOrigH) / 2.0).clamp(0.0, origH.toDouble());
      baseW = origW.toDouble();
      baseH = visibleOrigH;
    } else {
      // Sensor más ancho que el visor
      final visibleOrigW = origH * targetAspect;
      baseLeft = ((origW - visibleOrigW) / 2.0).clamp(0.0, origW.toDouble());
      baseTop = 0.0;
      baseW = visibleOrigW;
      baseH = origH.toDouble();
    }

    final guideProps = IntraoralPhotoAdjustment.getCanonicalGuideProportions(step);

    // RECORTE REAL OBLIGATORIO:
    // El contorno azul solo es guía visual de apoyo.
    // El recorte final toma el ancho horizontal completo pero altura limitada estrictamente
    // entre la línea roja superior (guideProps.top) y la línea roja inferior (guideProps.bottom).
    final double redCropX1 = baseLeft;
    final double redCropX2 = baseLeft + baseW;
    final double redCropY1 = (baseTop + baseH * guideProps.top).clamp(0.0, origH.toDouble());
    final double redCropY2 = (baseTop + baseH * guideProps.bottom).clamp(0.0, origH.toDouble());

    final redStripeRect = Rect.fromLTRB(redCropX1, redCropY1, redCropX2, redCropY2);

    final String tempDirPath = Directory.systemTemp.path;
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final stepSuffix = (step == 1) ? 'frontal' : ((step == 2) ? 'superior' : 'inferior');
    final outPath = targetPath ?? '$tempDirPath/intraoral_red_stripe_${stepSuffix}_$timestamp.png';

    return await cropAndSaveImage(
      sourceImage: uiImage,
      cropRect: redStripeRect,
      targetPath: outPath,
    );
  }

  /// Procesa el ajuste manual confirmado por el usuario, extrayendo la imagen recortada
  /// EXCLUSIVAMENTE a la FRANJA ROJA útil (ancho completo horizontal, altura entre líneas rojas).
  /// El contorno azul sirve únicamente como guía visual de apoyo.
  static Future<IntraoralPhotoAdjustment> processConfirmedAdjustment({
    required File originalFile,
    required int step,
    required double userScale,
    required Offset userOffset,
    required Size viewportSize,
    String source = 'GALLERY',
    ui.Image? preloadedImage,
  }) async {
    final uiImage = preloadedImage ?? await loadUiImage(originalFile);
    final origW = uiImage.width;
    final origH = uiImage.height;

    final guideProps = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
      step,
    );
    final effectiveScale = userScale;
    final effectiveOffset = userOffset;

    final scaledW = origW * effectiveScale;
    final scaledH = origH * effectiveScale;

    final guideTopPx = viewportSize.height * guideProps.top;
    final guideBottomPx = viewportSize.height * guideProps.bottom;

    // Posición del centro de la imagen en el canvas del viewport
    final double left = (viewportSize.width - scaledW) / 2.0 + effectiveOffset.dx;
    final double top = (viewportSize.height - scaledH) / 2.0 + effectiveOffset.dy;

    // FRANJA ROJA: Recorte útil de ancho completo entre las dos líneas rojas guía
    // Límites horizontales: todo el ancho útil del visor proyectado a la imagen original
    final double roiOrigX1 = ((0.0 - left) / effectiveScale).clamp(0.0, origW.toDouble());
    final double roiOrigX2 = ((viewportSize.width - left) / effectiveScale).clamp(0.0, origW.toDouble());
    // Límites verticales: estrictamente entre la línea roja superior y la inferior
    final double roiOrigY1 = ((guideTopPx - top) / effectiveScale).clamp(
      0.0,
      origH.toDouble(),
    );
    final double roiOrigY2 = ((guideBottomPx - top) / effectiveScale).clamp(
      0.0,
      origH.toDouble(),
    );

    final roiRectOrig = Rect.fromLTRB(
      roiOrigX1,
      roiOrigY1,
      roiOrigX2,
      roiOrigY2,
    );

    // Coordenadas normalizadas de la franja roja sobre sí misma
    const roiRectNorm = Rect.fromLTRB(
      0.0,
      0.0,
      1.0,
      1.0,
    );

    final String tempDirPath = Directory.systemTemp.path;

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final stepSuffix = (step == 1)
        ? 'frontal'
        : ((step == 2) ? 'superior' : 'inferior');

    final roiPath = '$tempDirPath/intraoral_red_stripe_${stepSuffix}_$timestamp.png';

    // Generar archivo de la FRANJA ROJA útil (única imagen guardada, analizada y renderizada)
    await cropAndSaveImage(
      sourceImage: uiImage,
      cropRect: roiRectOrig,
      targetPath: roiPath,
    );

    return IntraoralPhotoAdjustment(
      originalPath: originalFile.path,
      framedPath: roiPath, // Tanto framedPath como roiPath apuntan al recorte de la franja roja
      roiPath: roiPath,
      source: source,
      originalWidth: origW,
      originalHeight: origH,
      scale: effectiveScale,
      offsetX: effectiveOffset.dx,
      offsetY: effectiveOffset.dy,
      roiRectOriginal: roiRectOrig,
      roiRectNormalized: roiRectNorm,
      roiWidth: roiRectOrig.width.round(),
      roiHeight: roiRectOrig.height.round(),
    );
  }
}
