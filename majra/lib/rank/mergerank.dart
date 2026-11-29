import 'dart:convert';
import 'dart:math';
import '../models.dart';

/// MergeRank — on-device feed ranking.
///
/// Ported from the Tayar prototype's JS ranking core (MergeRank spec §4):
/// weighted sum over predicted action probabilities, bucketed candidate
/// generation, Thompson-sampling exploration, MMR diversity re-rank and
/// session-aware anti-addiction damping. The ranker is deliberately
/// invisible: no panels, no reasons, no sliders surface in the UI.
class MergeRank {
  static const _sig = <String, double>{
    'like': 1.0, 'save': 1.2, 'share': 1.4, 'rewatch': 0.9,
    'complete': 0.6, 'expand': 0.7, 'dwell': 0.5, 'skip': -0.35,
    'hide': -1.7, 'follow': 1.3, 'comment': 1.1, 'profile': 0.6,
  };

  Map<int, double> vec = {};        // topic affinity vector U
  Map<String, double> fmt = {'clip': 0.3, 'post': 0.3};
  Map<int, double> pos = {};        // Beta positives per topic
  Map<int, double> imp = {};        // Beta negatives per topic
  Map<int, double> sat = {};        // satisfaction probes per topic
  Set<String> seen = {};
  Set<String> hidden = {};          // not-interested items
  Set<String> blocked = {};         // blocked author ids
  int sessionStart = DateTime.now().millisecondsSinceEpoch;
  int sessSeen = 0;
  bool regretFlag = false;
  int _fastSkipsInRow = 0;

  final _rnd = Random();

  // ---------- persistence ----------
  Map<String, dynamic> toJson() => {
        'vec': vec.map((k, v) => MapEntry(k.toString(), v)),
        'fmt': fmt,
        'pos': pos.map((k, v) => MapEntry(k.toString(), v)),
        'imp': imp.map((k, v) => MapEntry(k.toString(), v)),
        'sat': sat.map((k, v) => MapEntry(k.toString(), v)),
        'seen': seen.toList(),
        'hidden': hidden.toList(),
        'blocked': blocked.toList(),
        'sessSeen': sessSeen,
      };

  void loadJson(Map<String, dynamic> j) {
    Map<int, double> im(Map? m) =>
        (m ?? {}).map<int, double>((k, v) => MapEntry(int.parse('$k'), (v as num).toDouble()));
    vec = im(j['vec'] as Map?);
    fmt = (j['fmt'] as Map?)?.map<String, double>((k, v) => MapEntry('$k', (v as num).toDouble())) ?? fmt;
    pos = im(j['pos'] as Map?);
    imp = im(j['imp'] as Map?);
    sat = im(j['sat'] as Map?);
    seen = {...?(j['seen'] as List?)?.map((e) => '$e')};
    hidden = {...?(j['hidden'] as List?)?.map((e) => '$e')};
    blocked = {...?(j['blocked'] as List?)?.map((e) => '$e')};
    sessSeen = (j['sessSeen'] as num?)?.toInt() ?? 0;
  }

  String encode() => jsonEncode(toJson());
  void decode(String s) {
    try { loadJson(jsonDecode(s) as Map<String, dynamic>); } catch (_) {}
  }

  // ---------- online learning from swipe signals (§4.1, §4.7) ----------
  void learn(ContentItem item, String sig) {
    final w = _sig[sig] ?? 0;
    if (w == 0) return;
    vec[item.topic] = ((vec[item.topic] ?? 0) + w * 0.22).clamp(0.0, 2.2);
    vec.updateAll((_, v) => v * 0.995);
    final key = item.type == ContentType.clip ? 'clip' : 'post';
    fmt[key] = ((fmt[key] ?? 0.3) + w * 0.03).clamp(0.0, 1.0);
    if (w > 0) {
      pos[item.topic] = (pos[item.topic] ?? 1) + w;
      _fastSkipsInRow = 0;
    } else {
      imp[item.topic] = (imp[item.topic] ?? 1) + w.abs();
    }
    if (sig == 'skip') {
      _fastSkipsInRow++;
      // regret signature: binge-without-enjoyment (§4.6.3)
      if (_fastSkipsInRow >= 3) regretFlag = true;
    }
    if (sig == 'hide') hidden.add(item.id);
    seen.add(item.id);
  }

  void satisfactionProbe(ContentItem item, bool worthIt) {
    sat[item.topic] = ((sat[item.topic] ?? 0) + (worthIt ? 0.4 : -0.4)).clamp(-1.0, 1.0);
  }

  double _aff(ContentItem i) {
    final n = sqrt(vec.values.fold<double>(0, (s, x) => s + x * x));
    return (vec[i.topic] ?? 0) / (n == 0 ? 1 : n);
  }

  double _betaMean(int t) => (pos[t] ?? 1) / ((pos[t] ?? 1) + (imp[t] ?? 1));

  // Marsaglia–Tsang gamma for Beta sampling (Thompson exploration)
  double _gauss() {
    double u, v, s;
    do {
      u = _rnd.nextDouble() * 2 - 1;
      v = _rnd.nextDouble() * 2 - 1;
      s = u * u + v * v;
    } while (s >= 1 || s == 0);
    return u * sqrt(-2 * log(s) / s);
  }

  double _gamma(double k) {
    if (k < 1) return _gamma(k + 1) * pow(_rnd.nextDouble(), 1 / k);
    final d = k - 1 / 3, c = 1 / sqrt(9 * d);
    while (true) {
      double x, v;
      do { x = _gauss(); v = pow(1 + c * x, 3).toDouble(); } while (v <= 0);
      final u = _rnd.nextDouble();
      if (u < 1 - 0.0331 * pow(x, 4) ||
          log(u) < 0.5 * x * x + d * (1 - v + log(v))) {
        return d * v;
      }
    }
  }

  double _betaSample(int t) {
    final a = pos[t] ?? 1, b = imp[t] ?? 1;
    return _gamma(a) / (_gamma(a) + _gamma(b));
  }

  // ---------- candidate generation over the local store (§4.2) ----------
  List<ContentItem> candidates(
    List<ContentItem> all,
    Set<String> feedIds,
    bool Function(String authorId) followed,
  ) {
    final pool = all
        .where((i) => !hidden.contains(i.id) && !feedIds.contains(i.id) && !blocked.contains(i.authorId))
        .toList();
    final recent = [...pool]..sort((a, b) => a.ageHours.compareTo(b.ageHours));
    final inNet = recent.where((i) => followed(i.authorId)).take(40);
    final byAff = ([...pool]..sort((a, b) => _aff(b).compareTo(_aff(a)))).take(60);
    final collab = pool.where((i) => i.peer >= 0 && i.attest > 20).toList()
      ..sort((a, b) => b.attest.compareTo(a.attest));
    final trend = [...pool]..sort((a, b) => (b.likes / (b.likes + 200)).compareTo(a.likes / (a.likes + 200)));
    final explor = [...pool]..sort((a, b) => _betaSample(b.topic).compareTo(_betaSample(a.topic)));
    final fresh = pool.where((i) => i.likes < 150).take(8);
    final set = <String, ContentItem>{};
    for (final i in [
      ...inNet, ...byAff, ...collab.take(25), ...trend.take(15), ...explor.take(15), ...fresh
    ]) {
      set[i.id] = i;
    }
    return set.values.toList();
  }

  // ---------- scoring: weighted sum over predicted actions (§4.3) ----------
  double score(ContentItem item, bool Function(String) followed) {
    double cl(double v, [double a = 0, double b = 1]) => v.clamp(a, b).toDouble();
    final a = cl(_aff(item));
    final bm = _betaMean(item.topic);
    final f = fmt[item.type == ContentType.clip ? 'clip' : 'post'] ?? 0.3;
    final pComplete = cl(0.15 + 0.5 * a + 0.3 * f + 0.15 * bm);
    final eWatch = cl(0.25 + 0.4 * a + 0.3 * f);
    final pLike = cl(0.06 + 0.45 * a + 0.25 * bm);
    final pShare = pLike * 0.4, pBookmark = pLike * 0.5;
    final pFollow = cl(0.04 + 0.2 * a + (followed(item.authorId) ? 0.2 : 0));
    final pProfile = cl(0.05 + 0.15 * a);
    final pSkip = cl((1 - a) * 0.55);
    final pNotInt = cl(pow(1 - a, 2) * 0.3);
    final fresh = exp(-item.ageHours / 48);
    final exploreB = 0.4 * _betaSample(item.topic);
    var s = 2.0 * pComplete + 1.5 * eWatch + 1.0 * pLike + 1.5 * pShare +
        1.2 * pBookmark + 1.3 * pFollow + 0.8 * pProfile -
        2.5 * pSkip - 4.0 * pNotInt + 0.5 * fresh + exploreB;
    s += 0.6 * (sat[item.topic] ?? 0); // satisfaction correction
    if (regretFlag && item.topic == _dominantTopic()) s *= 0.5;
    return s;
  }

  int _dominantTopic() {
    var best = -1; var bv = -1e9;
    vec.forEach((k, v) { if (v > bv) { bv = v; best = k; } });
    return best;
  }

  // ---------- feed assembly (§4.4, §4.6, §4.7) ----------
  List<ContentItem> nextBatch(
    List<ContentItem> all,
    Set<String> feedIds,
    bool Function(String) followed, {
    int n = 12,
    ContentType? only,
  }) {
    var cands = candidates(all, feedIds, followed);
    if (only != null) cands = cands.where((c) => c.type == only).toList();
    for (final c in cands) { c.score = score(c, followed); }
    cands.sort((a, b) => b.score.compareTo(a.score));

    // author decay + out-of-network discount + new-creator lift
    final cnt = <String, int>{};
    for (final i in cands) {
      final k = cnt[i.authorId] ?? 0; cnt[i.authorId] = k + 1;
      i.score *= max(0.2, pow(0.85, k)).toDouble();
      if (!followed(i.authorId)) i.score *= 0.85;
      if (i.likes < 150) i.score += 0.35;
    }

    final batch = _mmr(cands, min(n, cands.length));

    // hard rules: no consecutive same author; palette cleanser after 8 of dominant topic
    final dom = _dominantTopic();
    var domRun = 0;
    final out = <ContentItem>[];
    ContentItem? last = feedIds.isEmpty ? null : null;
    for (final it in batch) {
      if (last != null && last.authorId == it.authorId) {
        final alt = batch.firstWhere(
          (b) => !out.contains(b) && b.authorId != last!.authorId,
          orElse: () => it,
        );
        if (!identical(alt, it) && !out.contains(alt)) { out.add(alt); continue; }
      }
      domRun = it.topic == dom ? domRun + 1 : 0;
      out.add(it);
      if (domRun >= 8) {
        final pal = cands.where((c) => c.topic != dom && c.quality > 0.8 && !out.contains(c)).firstOrNull;
        if (pal != null) { out.add(pal); domRun = 0; }
      }
      last = it;
    }

    // session-aware damping (§4.6): mark tail items when session runs long
    final d = _damping();
    for (var ix = 0; ix < out.length; ix++) {
      if (d < 1 && ix > out.length / 2) out[ix].damped = true;
    }
    feedIds.addAll(out.map((e) => e.id));
    sessSeen += out.length;
    return out;
  }

  double _sim(ContentItem a, ContentItem b) =>
      (a.topic == b.topic ? 1 : 0) + (a.authorId == b.authorId ? 0.5 : 0);

  List<ContentItem> _mmr(List<ContentItem> cands, int k, {double lam = 0.7}) {
    final out = <ContentItem>[];
    final pool = [...cands];
    while (out.length < k && pool.isNotEmpty) {
      ContentItem? best; var bv = -1e18;
      for (final c in pool) {
        var mx = 0.0;
        for (final o in out) { mx = max(mx, _sim(c, o)); }
        final v = lam * c.score - (1 - lam) * mx;
        if (v > bv) { bv = v; best = c; }
      }
      pool.remove(best); out.add(best!);
    }
    return out;
  }

  double sessionMinutes() =>
      (DateTime.now().millisecondsSinceEpoch - sessionStart) / 60000;

  double _damping() {
    const limit = 20.0;
    final over = max(0.0, sessionMinutes() - limit);
    return 1 / (1 + over * 0.15);
  }

  void newSession() {
    sessionStart = DateTime.now().millisecondsSinceEpoch;
    sessSeen = 0;
    regretFlag = false;
    _fastSkipsInRow = 0;
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
