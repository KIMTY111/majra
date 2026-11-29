import 'package:flutter/material.dart';

/// Shared shell for diagnostic variants: big variant label + scrolling log.
class DiagApp extends StatefulWidget {
  final String variant;
  final Future<void> Function(void Function(String line) log)? probe;
  const DiagApp({super.key, required this.variant, this.probe});

  @override
  State<DiagApp> createState() => _DiagAppState();
}

class _DiagAppState extends State<DiagApp> {
  final lines = <String>['boot ok'];

  @override
  void initState() {
    super.initState();
    final p = widget.probe;
    if (p != null) {
      p((l) { if (mounted) setState(() => lines.add(l)); });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF0C0E14),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1A2030),
          title: Text('MAJRA DIAG ${widget.variant}',
            style: const TextStyle(color: Colors.white, fontSize: 22,
              fontWeight: FontWeight.bold, letterSpacing: 2)),
        ),
        body: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: lines.length,
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(lines[i],
              style: const TextStyle(color: Color(0xFF9BA4B5), fontSize: 15,
                fontFamily: 'monospace')),
          ),
        ),
      ),
    );
  }
}
