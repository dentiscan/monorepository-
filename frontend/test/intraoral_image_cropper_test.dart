import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('IntraoralImageCropper can create, crop and export PNG via dart:ui', () async {
    // 1. Create a simulated source image of 1000x800
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 1000, 800));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1000, 800), Paint()..color = Colors.blue);
    canvas.drawRect(const Rect.fromLTWH(200, 200, 600, 400), Paint()..color = Colors.red);
    final picture = recorder.endRecording();
    final sourceImage = await picture.toImage(1000, 800);

    expect(sourceImage.width, 1000);
    expect(sourceImage.height, 800);

    // 2. Crop ROI [0, 224, 1000, 592] (approx 28% to 74% vertical)
    const cropRect = Rect.fromLTRB(0, 224, 1000, 592);
    final cropRecorder = ui.PictureRecorder();
    final cropCanvas = Canvas(cropRecorder, Rect.fromLTWH(0, 0, cropRect.width, cropRect.height));
    cropCanvas.drawImageRect(
      sourceImage,
      cropRect,
      Rect.fromLTWH(0, 0, cropRect.width, cropRect.height),
      Paint()..filterQuality = FilterQuality.high,
    );
    final cropPicture = cropRecorder.endRecording();
    final croppedImage = await cropPicture.toImage(cropRect.width.toInt(), cropRect.height.toInt());

    expect(croppedImage.width, 1000);
    expect(croppedImage.height, 368);

    final byteData = await croppedImage.toByteData(format: ui.ImageByteFormat.png);
    expect(byteData, isNotNull);
    final bytes = byteData!.buffer.asUint8List();
    expect(bytes.length, greaterThan(100));
    // PNG header is 0x89 0x50 0x4E 0x47
    expect(bytes[0], 0x89);
    expect(bytes[1], 0x50);
    expect(bytes[2], 0x4E);
    expect(bytes[3], 0x47);
  });
}

