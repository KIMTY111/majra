import 'package:flutter/material.dart';
import '../../p2p/gossip.dart';
import '../../theme.dart';

/// Small network status card: on-device identity + nearby peers. This is the
/// only visible surface of the P2P layer — no technical noise.
class NetworkCard extends StatelessWidget {
  final Gossip gossip;
  const NetworkCard({super.key, required this.gossip});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: gossip,
      builder: (context, _) {
        final n = gossip.peerCount;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Mj.card, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Mj.line)),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(
                color: Mj.teal.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(13)),
              child: Icon(Icons.hub_outlined,
                color: n > 0 ? Mj.teal : Mj.faint, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                n > 0 ? 'متصل بـ $n ${n == 1 ? 'جهاز' : 'أجهزة'} قريبة' : 'بتدوّر على أجهزة قريبة…',
                style: const TextStyle(fontFamily: Mj.body, fontWeight: FontWeight.w700,
                  fontSize: 13.5, color: Mj.ink)),
              const SizedBox(height: 3),
              Text(
                'هويتك: ${gossip.identity.pubkey.substring(0, 10)}… · المحتوى على موبايلك',
                style: const TextStyle(fontFamily: Mj.body, fontSize: 11.5, color: Mj.faint),
                textDirection: TextDirection.rtl),
            ])),
          ]),
        );
      },
    );
  }
}
