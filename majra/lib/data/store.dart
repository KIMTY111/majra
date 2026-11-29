import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../p2p/identity.dart';
import '../p2p/gossip.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models.dart';
import '../rank/mergerank.dart';
import 'seed.dart';

/// Central app state: authors, content, my actions, and the hidden ranker.
class Store extends ChangeNotifier {
  final authors = <String, Author>{};
  final items = <ContentItem>[];
  final ranker = MergeRank();

  Author me = Author(id: 'me', handle: '@ana', name: 'أنا',
    bio: 'لسه بكتشف مجرى', hue: 7);
  bool ready = false;
  Identity? identity;
  Gossip? gossip;
  int _mySeq = 0;
  String _myPrev = '';
  final liked = <String>{};
  final saved = <String>{};
  final reposted = <String>{};
  final _clipFeedIds = <String>{};
  final _postFeedIds = <String>{};
  final clipFeed = <ContentItem>[];
  final postFeed = <ContentItem>[];

  SharedPreferences? _prefs;

  /// Crash-proof init: every section is independently guarded, and [ready]
  /// flips true at the end no matter what, so the UI always opens.
  Future<void> init() async {
    authors[me.id] = me;
    try { seedInto(authors, items); } catch (_) {}
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {}
    try {
      final savedRanker = _prefs?.getString('ranker');
      if (savedRanker != null) ranker.decode(savedRanker);
      liked.addAll(_prefs?.getStringList('liked') ?? []);
      saved.addAll(_prefs?.getStringList('saved') ?? []);
      reposted.addAll(_prefs?.getStringList('reposted') ?? []);
      for (final id in _prefs?.getStringList('follows') ?? []) {
        authors[id]?.followedByMe = true;
      }
      final myName = _prefs?.getString('me.name');
      if (myName != null) {
        me = Author(id: 'me', handle: _prefs?.getString('me.handle') ?? '@ana',
            name: myName, bio: _prefs?.getString('me.bio') ?? me.bio, hue: 7);
        authors['me'] = me;
      }
      _loadMessages();
    } catch (_) {}
    try { await _initP2P(); } catch (_) {}
    try {
      ranker.newSession();
      refillClipFeed();
      refillPostFeed();
    } catch (_) {}
    ready = true;
    notifyListeners();
  }

  bool followed(String authorId) => authors[authorId]?.followedByMe ?? false;

  void _persist() {
    _prefs?.setString('ranker', ranker.encode());
    _prefs?.setStringList('liked', liked.toList());
    _prefs?.setStringList('saved', saved.toList());
    _prefs?.setStringList('reposted', reposted.toList());
    _prefs?.setStringList('follows',
        authors.values.where((a) => a.followedByMe).map((a) => a.id).toList());
  }

  // ---------- feeds ----------
  void refillClipFeed() {
    clipFeed.addAll(ranker.nextBatch(
      items.where((i) => i.type == ContentType.clip).toList(),
      _clipFeedIds, followed, n: 10, only: ContentType.clip));
  }

  void refillPostFeed() {
    postFeed.addAll(ranker.nextBatch(
      items.where((i) => i.type == ContentType.post).toList(),
      _postFeedIds, followed, n: 15, only: ContentType.post));
  }

  List<ContentItem> get followingTimeline {
    final l = items
        .where((i) => i.type == ContentType.post && followed(i.authorId))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  List<ContentItem> clipsOf(String authorId) =>
      items.where((i) => i.authorId == authorId && i.type == ContentType.clip).toList();

  List<ContentItem> postsOf(String authorId) {
    final l = items
        .where((i) => i.authorId == authorId && i.type == ContentType.post)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  // ---------- actions ----------
  void toggleLike(ContentItem i) {
    if (liked.remove(i.id)) { i.likes--; }
    else { liked.add(i.id); i.likes++; ranker.learn(i, 'like'); }
    _persist(); notifyListeners();
  }

  void toggleSave(ContentItem i) {
    if (saved.remove(i.id)) { i.saves--; }
    else { saved.add(i.id); i.saves++; ranker.learn(i, 'save'); }
    _persist(); notifyListeners();
  }

  void probe(ContentItem i, bool worthIt) {
    ranker.satisfactionProbe(i, worthIt);
    _persist();
  }

  void repost(ContentItem i) {
    if (reposted.add(i.id)) { i.reposts++; ranker.learn(i, 'share'); }
    _persist(); notifyListeners();
  }

  void share(ContentItem i) => ranker.learn(i, 'share');

  void addComment(ContentItem i, String text) {
    i.commentsList.add(Comment(
      id: 'c${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id, text: text, createdAt: DateTime.now()));
    ranker.learn(i, 'comment');
    _persist(); notifyListeners();
  }

  void toggleFollow(Author a) {
    a.followedByMe = !a.followedByMe;
    a.followers += a.followedByMe ? 1 : -1;
    if (a.followedByMe) {
      final recent = items.where((i) => i.authorId == a.id).firstOrNull;
      if (recent != null) ranker.learn(recent, 'follow');
    }
    _persist(); notifyListeners();
  }

  void notInterested(ContentItem i) {
    ranker.learn(i, 'hide');
    clipFeed.removeWhere((e) => e.id == i.id);
    postFeed.removeWhere((e) => e.id == i.id);
    _persist(); notifyListeners();
  }

  void signal(ContentItem i, String sig) {
    ranker.learn(i, sig);
    _persist();
  }


  final conversations = <String, Conversation>{};

  void sendMessage(String peerId, String text) {
    final conv = conversations.putIfAbsent(peerId, () => Conversation(peerId: peerId));
    conv.messages.add(Message(
      id: 'm${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id, text: text, createdAt: DateTime.now(), delivered: false));
    _persistMessages();
    notifyListeners();
  }

  void _persistMessages() {
    final map = conversations.map((k, v) => MapEntry(k, v.messages
        .map((m) => {'a': m.authorId, 't': m.text, 'ts': m.createdAt.millisecondsSinceEpoch, 'd': m.delivered})
        .toList()));
    _prefs?.setString('dms', jsonEncode(map));
  }

  void _loadMessages() {
    final raw = _prefs?.getString('dms');
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((k, v) {
        conversations[k] = Conversation(peerId: k, messages: [
          for (final m in (v as List))
            Message(id: 'm${m['ts']}', authorId: m['a'] as String, text: m['t'] as String,
              createdAt: DateTime.fromMillisecondsSinceEpoch(m['ts'] as int),
              delivered: m['d'] as bool? ?? false),
        ]);
      });
    } catch (_) {}
  }

  void addClipFile(String path, String caption, int topic) {
    final c = ContentItem(
      id: 'u${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id, type: ContentType.clip, text: caption,
      clipFile: path, durationSec: 0, topic: topic, createdAt: DateTime.now(),
      quality: 0.5,
    );
    items.insert(0, c);
    clipFeed.insert(0, c);
    _clipFeedIds.add(c.id);
    notifyListeners();
    _publishClipRecord(c);
  }

  void addPost(String text) {
    final p = ContentItem(
      id: 'p${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id, type: ContentType.post, text: text,
      topic: 0, createdAt: DateTime.now(), quality: 0.5,
    );
    items.insert(0, p);
    postFeed.insert(0, p);
    _postFeedIds.add(p.id);
    notifyListeners();
  }

  void updateMe({String? name, String? handle, String? bio}) {
    me = Author(
      id: me.id,
      handle: handle ?? me.handle,
      name: name ?? me.name,
      bio: bio ?? me.bio,
      hue: me.hue,
      followers: me.followers,
      followedByMe: me.followedByMe,
    );
    authors['me'] = me;
    _prefs?.setString('me.name', me.name);
    _prefs?.setString('me.handle', me.handle);
    _prefs?.setString('me.bio', me.bio);
    notifyListeners();
  }

  // ---------- P2P ----------
  Future<void> _initP2P() async {
    try {
      final seed = _prefs?.getString('identity.seed');
      identity = seed == null ? await Identity.create() : await Identity.restore(seed);
      if (seed == null) _prefs?.setString('identity.seed', await identity!.exportSeed());
      final g = Gossip(identity: identity!, myName: me.name);
      gossip = g;
      g.haveIds = () => g.records.keys.toList();
      g.pendingDmsFor = _pendingDmsFor;
      g.onRecord = _onRemoteRecord;
      g.onDm = _onRemoteDm;
      g.onDmAck = _onDmAck;
      g.onAttest = _onAttest;
      g.blobBytesFor = _blobBytesFor;
      g.onBlob = _onRemoteBlob;
      g.hasBlob = (id) => items.any((i) => i.id == id && i.clipFile != null);
      g.addListener(notifyListeners);
      await g.start();
    } catch (_) {}
  }

  /// Register a discovered peer as a shadow author so it can render in UI.
  Author authorForPub(String pub, {String name = ''}) {
    final id = 'pub:\$pub';
    return authors.putIfAbsent(id, () => Author(
      id: id, handle: '@${pub.substring(0, 8)}',
      name: name.isEmpty ? 'جهاز ${pub.substring(0, 6)}' : name,
      bio: 'جهاز على شبكتك', hue: pub.hashCode.abs() % 128,
    ));
  }

  Future<void> _publishRecord(String kind, Map<String, dynamic> body) async {
    final g = gossip, id = identity;
    if (g == null || id == null) return;
    try {
      final rec = await SignedRecord.create(id,
          seq: ++_mySeq, prev: _myPrev, kind: kind, body: body);
      _myPrev = rec.id;
      g.records[rec.id] = rec;
    } catch (_) {}
  }

  Future<void> _publishClipRecord(ContentItem c) async {
    final body = <String, dynamic>{'caption': c.text, 'topic': c.topic};
    try {
      final f = File(c.clipFile!);
      final bytes = await f.readAsBytes();
      if (bytes.length < 6 * 1024 * 1024) {
        body['b64'] = base64Encode(bytes);
      } else {
        // large clip: advertise blob metadata; peers pull it in chunks
        body['blob'] = {'size': bytes.length,
          'sha256': Identity.contentId(bytes)};
      }
    } catch (_) {
      body['unavailable'] = true;
    }
    await _publishRecord('clip', body);
  }

  Future<void> _onRemoteRecord(SignedRecord rec) async {
    switch (rec.kind) {
      case 'post':
        final a = authorForPub(rec.authorPub);
        final item = ContentItem(
          id: rec.id, authorId: a.id, type: ContentType.post,
          text: (rec.body['text'] as String?) ?? '',
          topic: (rec.body['topic'] as num?)?.toInt() ?? 0,
          createdAt: DateTime.fromMillisecondsSinceEpoch(rec.ts),
          quality: 0.5,
        );
        if (items.any((i) => i.id == item.id)) return;
        items.add(item);
        notifyListeners();
        break;
      case 'clip':
        final b64 = rec.body['b64'] as String?;
        if (b64 == null) return;
        final a = authorForPub(rec.authorPub);
        try {
          final dir = await getApplicationDocumentsDirectory();
          final path = '${dir.path}/${rec.id}.mp4';
          await File(path).writeAsBytes(base64Decode(b64), flush: true);
          final item = ContentItem(
            id: rec.id, authorId: a.id, type: ContentType.clip,
            text: (rec.body['caption'] as String?) ?? '',
            clipFile: path,
            topic: (rec.body['topic'] as num?)?.toInt() ?? 0,
            createdAt: DateTime.fromMillisecondsSinceEpoch(rec.ts),
            quality: 0.5,
          );
          if (items.any((i) => i.id == item.id)) return;
          items.add(item);
          notifyListeners();
        } catch (_) {}
        break;
    }
  }

  /// Serve a clip blob we host (chunked transfer for clips >= 6MB).
  Future<List<int>?> _blobBytesFor(String id) async {
    try {
      for (final i in items) {
        if (i.id == id && i.clipFile != null) {
          return await File(i.clipFile!).readAsBytes();
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// A verified blob arrived from a peer: persist and surface the clip.
  Future<void> _onRemoteBlob(String id, List<int> bytes) async {
    final rec = gossip?.records[id];
    if (rec == null || rec.kind != 'clip') return;
    if (items.any((i) => i.id == id)) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/$id.mp4';
      await File(path).writeAsBytes(bytes, flush: true);
      final a = authorForPub(rec.authorPub);
      items.add(ContentItem(
        id: id, authorId: a.id, type: ContentType.clip,
        text: (rec.body['caption'] as String?) ?? '',
        clipFile: path,
        topic: (rec.body['topic'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(rec.ts),
        quality: 0.5,
      ));
      notifyListeners();
    } catch (_) {}
  }

  List<Map<String, dynamic>> _pendingDmsFor(String peerPub) {
    final conv = conversations['pub:\$peerPub'];
    if (conv == null) return const [];
    final myPub = identity?.pubkey ?? '';
    return [
      for (final m in conv.messages.where((m) => m.authorId == 'me' && !m.delivered))
        {'t': 'dm', 'from': myPub, 'to': peerPub, 'id': m.id,
         'text': m.text, 'ts': m.createdAt.millisecondsSinceEpoch},
    ];
  }

  void _onRemoteDm(String fromPub, String text, String id, int ts) {
    if (fromPub.isEmpty || text.isEmpty) return;
    final a = authorForPub(fromPub, name: gossip?.peers[fromPub]?.name ?? '');
    final conv = conversations.putIfAbsent(a.id, () => Conversation(peerId: a.id));
    if (conv.messages.any((m) => m.id == id)) return;
    conv.messages.add(Message(id: id, authorId: a.id, text: text,
        createdAt: DateTime.fromMillisecondsSinceEpoch(ts), delivered: true));
    _persistMessages();
    notifyListeners();
  }

  void _onDmAck(String dmId) {
    for (final conv in conversations.values) {
      for (final m in conv.messages) {
        if (m.id == dmId) { m.delivered = true; }
      }
    }
    _persistMessages();
    notifyListeners();
  }

  void _onAttest(String fromPub, Map<String, int> counts) {
    // web-of-trust: only followed peers' attestations move the counts (§5.5)
    final a = authors['pub:\$fromPub'];
    if (a == null || !a.followedByMe) return;
    counts.forEach((itemId, n) {
      for (final i in items) {
        if (i.id == itemId) i.attest += n;
      }
    });
  }

  String fmtCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}م';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}ك';
    return '$n';
  }

  String fmtTime(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'الآن';
    if (d.inMinutes < 60) return 'قبل ${d.inMinutes} د';
    if (d.inHours < 24) return 'قبل ${d.inHours} س';
    if (d.inDays < 7) return 'قبل ${d.inDays} يوم';
    return 'قبل ${(d.inDays / 7).floor()} أسبوع';
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
