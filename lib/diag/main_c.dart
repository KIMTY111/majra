import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'diag_shell.dart';

/// Variant C: camera only.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(DiagApp(variant: 'C — camera', probe: (log) async {
    try {
      log('availableCameras()...');
      final cams = await availableCameras();
      log('cameras: ${cams.length}');
      if (cams.isEmpty) { log('NO CAMERAS'); return; }
      final ctrl = CameraController(cams.first, ResolutionPreset.low,
        enableAudio: false);
      log('initialize()...');
      await ctrl.initialize();
      log('camera OK: ${ctrl.value.previewSize}');
      await ctrl.dispose();
    } catch (e) {
      log('CAMERA ERROR: $e');
    }
  }));
}
