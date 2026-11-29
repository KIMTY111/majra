import 'dart:math';

enum ContentType { clip, post }

class Author {
  final String id;
  final String handle;
  final String name;
  final String bio;
  final int hue; // avatar gradient seed
  int followers;
  bool followedByMe;

  Author({
    required this.id,
    required this.handle,
    required this.name,
    required this.bio,
    required this.hue,
    this.followers = 0,
    this.followedByMe = false,
  });

  /// Deterministic two-tone gradient avatar colors derived from [hue].
  (int, int) get avatarColors {
    final r = Random(hue);
    int c(double h, double s, double l) {
      // simple HSL -> ARGB
      final c = (1 - (2 * l - 1).abs()) * s;
      final x = c * (1 - ((h / 60) % 2 - 1).abs());
      final m = l - c / 2;
      late double rr, gg, bb;
      if (h < 60) { rr = c; gg = x; bb = 0; }
      else if (h < 120) { rr = x; gg = c; bb = 0; }
      else if (h < 180) { rr = 0; gg = c; bb = x; }
      else if (h < 240) { rr = 0; gg = x; bb = c; }
      else if (h < 300) { rr = x; gg = 0; bb = c; }
      else { rr = c; gg = 0; bb = x; }
      int ch(double v) => ((v + m) * 255).round().clamp(0, 255);
      return 0xFF000000 | (ch(rr) << 16) | (ch(gg) << 8) | ch(bb);
    }
    final h = r.nextDouble() * 360;
    return (c(h, 0.55, 0.42), c((h + 55) % 360, 0.6, 0.3));
  }
}

class Comment {
  final String id;
  final String authorId;
  final String text;
  final DateTime createdAt;
  const Comment({required this.id, required this.authorId, required this.text, required this.createdAt});
}

class ContentItem {
  final String id;
  final String authorId;
  final ContentType type;
  final String text;        // post body or clip caption
  final String? clipAsset;  // bundled asset path for seed clips
  final String? clipFile;   // on-device file path for user clips
  final String? posterAsset;
  final double durationSec; // clips
  final int topic;          // index into Topics.list
  final DateTime createdAt;
  final int peer;           // -1 none, else peer index (attestation source)
  final double quality;     // editorial quality prior 0..1 (from attestation)
  int attest;               // peer engagement attestations
  int likes;
  int reposts;
  int saves;
  final List<Comment> commentsList;

  // transient ranking fields
  double score = 0;
  bool damped = false;

  ContentItem({
    required this.id,
    required this.authorId,
    required this.type,
    required this.text,
    this.clipAsset,
    this.posterAsset,
    this.clipFile = null,
    this.durationSec = 0,
    required this.topic,
    required this.createdAt,
    this.peer = -1,
    this.quality = 0.5,
    this.attest = 0,
    this.likes = 0,
    this.reposts = 0,
    this.saves = 0,
    List<Comment>? commentsList,
  }) : commentsList = commentsList ?? [];

  double get ageHours => DateTime.now().difference(createdAt).inMinutes / 60.0;
}

class Topics {
  static const list = <String>[
    'تقنية', 'ألعاب', 'طبخ', 'سفر', 'كورة',
    'سينما', 'موسيقى', 'كوميديا', 'علوم', 'عربيات',
  ];
  static const en = <String>[
    'tech', 'gaming', 'cooking', 'travel', 'football',
    'cinema', 'music', 'comedy', 'science', 'cars',
  ];
}


class Message {
  final String id;
  final String authorId; // 'me' or peer author id
  final String text;
  final DateTime createdAt;
  bool delivered; // false until P2P transport confirms (M3)
  Message({required this.id, required this.authorId, required this.text,
    required this.createdAt, this.delivered = false});
}

class Conversation {
  final String peerId;
  final List<Message> messages;
  Conversation({required this.peerId, List<Message>? messages})
      : messages = messages ?? [];
}
