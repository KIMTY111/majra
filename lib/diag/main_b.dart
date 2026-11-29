import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'diag_shell.dart';

/// Variant B: video_player only, plays one bundled seed clip.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  VideoPlayerController? c;
  runApp(DiagApp(variant: 'B — video', probe: (log) async {
    try {
      log('creating asset controller...');
      c = VideoPlayerController.asset('assets/clips/v1.mp4');
      log('initialize()...');
      await c!.initialize();
      log('initialized: ${c!.value.size.width}x${c!.value.size.height}');
      await c!.setLooping(true);
      await c!.play();
      log('playing OK');
    } catch (e) {
      log('VIDEO ERROR: $e');
    }
  }));
}
