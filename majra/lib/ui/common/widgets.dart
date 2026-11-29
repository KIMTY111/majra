import 'package:flutter/material.dart';
import '../../models.dart';
import '../../theme.dart';

/// Gradient avatar with the author's first letter — deterministic per author.
class Avatar extends StatelessWidget {
  final Author author;
  final double radius;
  const Avatar(this.author, {super.key, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final (c1, c2) = author.avatarColors;
    return Container(
      width: radius * 2, height: radius * 2,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topRight, end: Alignment.bottomLeft,
          colors: [Color(c1), Color(c2)]),
        border: Border.all(color: Mj.line, width: 1),
      ),
      alignment: Alignment.center,
      child: Text(
        author.name.isEmpty ? '؟' : author.name.characters.first,
        style: TextStyle(
          fontFamily: Mj.display, fontWeight: FontWeight.w700,
          color: Colors.white, fontSize: radius * 0.95, height: 1.1),
      ),
    );
  }
}

class CountLabel extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final double size;
  const CountLabel(this.icon, this.label, {super.key, this.color = Mj.ink, this.onTap, this.size = 26});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: size),
          const SizedBox(height: 3),
          Text(label, style: const TextStyle(
            fontFamily: Mj.body, color: Mj.ink, fontSize: 11.5,
            fontWeight: FontWeight.w500, shadows: [Shadow(blurRadius: 6, color: Colors.black54)])),
        ]),
      ),
    );
  }
}

void mjSnack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
}
