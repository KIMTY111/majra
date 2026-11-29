import 'package:flutter/material.dart';
import '../../theme.dart';

/// A quiet full-page card the ranker drops into the clip feed when it damps
/// the session (long continuous watching). Not dismissible-scary: it scrolls
/// away like any other page.
class CalmCard extends StatelessWidget {
  const CalmCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Mj.bg,
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72, height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [
                Mj.teal.withValues(alpha: 0.25),
                Mj.amber.withValues(alpha: 0.25),
              ]),
            ),
            child: const Icon(Icons.self_improvement_rounded, size: 36, color: Mj.teal),
          ),
          const SizedBox(height: 24),
          const Text('خد نفس',
            style: TextStyle(fontFamily: Mj.display, fontSize: 28, color: Mj.ink)),
          const SizedBox(height: 10),
          const Text(
            'قاعد بتتفرج من فترة. لو حابب تكمّل كمّل، بس دي لحظة كويسة توقف عندها.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: Mj.body, fontSize: 15, height: 1.7, color: Mj.sub),
          ),
        ],
      ),
    );
  }
}
