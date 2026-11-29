import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import '../../data/store.dart';
import '../../models.dart';
import '../../theme.dart';
import '../common/transitions.dart';

/// Record a clip with the device camera, then caption + publish locally.
class RecordScreen extends StatefulWidget {
  final Store store;
  const RecordScreen({super.key, required this.store});

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  CameraController? _cam;
  bool _recording = false;
  bool _denied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final cam = await Permission.camera.request();
    final mic = await Permission.microphone.request();
    if (!cam.isGranted || !mic.isGranted) {
      setState(() => _denied = true);
      return;
    }
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) { setState(() => _error = 'مفيش كاميرا متاحة'); return; }
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cams.first);
      final ctrl = CameraController(back, ResolutionPreset.medium, enableAudio: true);
      await ctrl.initialize();
      if (!mounted) { await ctrl.dispose(); return; }
      setState(() => _cam = ctrl);
    } catch (e) {
      setState(() => _error = 'الكاميرا مشتغلتش');
    }
  }

  @override
  void dispose() {
    _cam?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final c = _cam;
    if (c == null) return;
    if (_recording) {
      final file = await c.stopVideoRecording();
      setState(() => _recording = false);
      if (!mounted) return;
      Navigator.pushReplacement(context, mjRoute(ClipPublishScreen(store: widget.store, videoPath: file.path),
      ));
    } else {
      await c.startVideoRecording();
      setState(() => _recording = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_denied) {
      return _Scaffold(child: Center(child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.videocam_off_outlined, color: Mj.faint, size: 44),
          const SizedBox(height: 12),
          const Text('محتاجين إذن الكاميرا والمايك عشان التصوير',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: Mj.body, color: Mj.sub, height: 1.6)),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Mj.amber,
              foregroundColor: const Color(0xFF1A1206)),
            onPressed: () => openAppSettings(),
            child: const Text('افتح الإعدادات', style: TextStyle(fontFamily: Mj.display,
              fontWeight: FontWeight.w700)),
          ),
        ]),
      )));
    }
    if (_error != null) {
      return _Scaffold(child: Center(child: Text(_error!,
        style: const TextStyle(fontFamily: Mj.body, color: Mj.sub))));
    }
    final c = _cam;
    if (c == null || !c.value.isInitialized) {
      return const _Scaffold(child: Center(child:
        CircularProgressIndicator(color: Mj.amber, strokeWidth: 2.4)));
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(fit: StackFit.expand, children: [
        Center(child: AspectRatio(aspectRatio: 1 / c.value.aspectRatio,
          child: CameraPreview(c))),
        Positioned(top: 44, right: 16, child: IconButton(
          icon: const Icon(Icons.close, color: Colors.white, size: 28),
          onPressed: () => Navigator.pop(context))),
        if (_recording)
          const Positioned(top: 52, left: 0, right: 0, child: Center(child:
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, color: Mj.rose, size: 12),
              SizedBox(width: 6),
              Text('بتسجّل', style: TextStyle(fontFamily: Mj.body,
                color: Colors.white, fontSize: 14)),
            ]))),
        Positioned(bottom: 40, left: 0, right: 0, child: Center(child:
          GestureDetector(
            onTap: _toggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 76, height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 5),
                color: _recording ? Mj.rose : Colors.transparent),
              child: _recording
                  ? const Center(child: Icon(Icons.stop, color: Colors.white, size: 34))
                  : null,
            ),
          ))),
      ]),
    );
  }
}

class _Scaffold extends StatelessWidget {
  final Widget child;
  const _Scaffold({required this.child});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('صوّر مقطع')), body: child);
}

/// Preview a recorded/picked clip, add caption + topic, publish.
class ClipPublishScreen extends StatefulWidget {
  final Store store;
  final String videoPath;
  const ClipPublishScreen({super.key, required this.store, required this.videoPath});

  @override
  State<ClipPublishScreen> createState() => _ClipPublishScreenState();
}

class _ClipPublishScreenState extends State<ClipPublishScreen> {
  VideoPlayerController? _v;
  final _caption = TextEditingController();
  int _topic = 0;

  @override
  void initState() {
    super.initState();
    _v = VideoPlayerController.file(File(widget.videoPath))
      ..setLooping(true).catchError((_) {})
      ..initialize().then((_) {
        if (mounted) { setState(() {}); _v?.play().catchError((_) {}); }
      }).catchError((_) {});
  }

  @override
  void dispose() {
    _v?.dispose();
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _v?.value.isInitialized ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('انشر المقطع')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: AspectRatio(
            aspectRatio: ready ? _v!.value.aspectRatio : 9 / 16,
            child: Container(
              color: Colors.black,
              child: ready ? VideoPlayer(_v!) : const Center(
                child: CircularProgressIndicator(color: Mj.amber, strokeWidth: 2.4)),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _caption, maxLines: 2,
          decoration: const InputDecoration(hintText: 'اكتب وصف للمقطع…'),
        ),
        const SizedBox(height: 14),
        Text('الموضوع', style: Mj.h(size: 15, color: Mj.sub)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < Topics.list.length; i++)
            ChoiceChip(
              label: Text(Topics.list[i]),
              selected: _topic == i,
              onSelected: (_) => setState(() => _topic = i),
              selectedColor: Mj.amber.withValues(alpha: 0.25),
              labelStyle: TextStyle(fontFamily: Mj.body,
                color: _topic == i ? Mj.amber : Mj.sub,
                fontWeight: _topic == i ? FontWeight.w700 : FontWeight.w400),
              backgroundColor: Mj.card,
              side: BorderSide(color: _topic == i ? Mj.amber : Mj.line),
            ),
        ]),
        const SizedBox(height: 22),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Mj.amber, foregroundColor: const Color(0xFF1A1206),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          onPressed: () {
            widget.store.addClipFile(
              widget.videoPath,
              _caption.text.trim().isEmpty ? 'مقطع جديد' : _caption.text.trim(),
              _topic,
            );
            Navigator.popUntil(context, (r) => r.isFirst);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('المقطع اتنشر في المجرى ✅')));
          },
          icon: const Icon(Icons.rocket_launch_outlined),
          label: const Text('انشر', style: TextStyle(fontFamily: Mj.display,
            fontWeight: FontWeight.w700, fontSize: 16)),
        ),
        const SizedBox(height: 10),
        const Text('المقطع بيتخزن على موبايلك وهينتشر لأقرانك لما الاتصال ند-لند يشتغل',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: Mj.body, color: Mj.faint, fontSize: 11.5, height: 1.5)),
      ]),
    );
  }
}
