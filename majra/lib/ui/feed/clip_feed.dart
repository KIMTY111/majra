import 'dart:async';
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../data/store.dart';
import '../../models.dart';
import '../../theme.dart';
import '../common/widgets.dart';
import '../profile/profile.dart';
import 'calm_card.dart';
import 'comments_sheet.dart';
import '../common/transitions.dart';

/// TikTok-style full-screen vertical clip feed. Every swipe, dwell, like and
/// skip feeds the hidden on-device ranker.
class ClipFeed extends StatefulWidget {
  final Store store;
  const ClipFeed({super.key, required this.store});

  @override
  State<ClipFeed> createState() => _ClipFeedState();
}

class _ClipFeedState extends State<ClipFeed> {
  final _page = PageController();
  int _index = 0;
  final _watchStart = <int, DateTime>{};
  final _watchedMs = <int, int>{};

  Store get s => widget.store;

  @override
  void initState() {
    super.initState();
    _watchStart[0] = DateTime.now();
  }

  void _settleWatch(int oldIndex) {
    final start = _watchStart.remove(oldIndex);
    if (start == null || oldIndex >= s.clipFeed.length) return;
    final ms = DateTime.now().difference(start).inMilliseconds + (_watchedMs[oldIndex] ?? 0);
    final ci = _clipIndexFor(oldIndex);
    if (ci < 0 || ci >= s.clipFeed.length) return;
    final item = s.clipFeed[ci];
    if (ms < 600) {
      s.signal(item, 'skip'); // fast swipe-through
    } else {
      s.signal(item, 'dwell');
    }
  }

  void _onPage(int i) {
    _settleWatch(_index);
    _watchStart[i] = DateTime.now();
    setState(() => _index = i);
    if (i >= s.clipFeed.length - 3) s.refillClipFeed();
  }

  int _clipIndexFor(int displayIx) {
    // Map display index to clipFeed index, skipping the calm card slot.
    final calmIx = s.clipFeed.indexWhere((c) => c.damped);
    return (calmIx >= 0 && displayIx > calmIx) ? displayIx - 1 : displayIx;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        if (s.clipFeed.isEmpty) {
          return const Center(child: Text('مفيش مقاطع دلوقتي',
            style: TextStyle(color: Mj.sub, fontFamily: Mj.body)));
        }
        // Display list: clips plus one calm card inserted before the first
        // ranker-damped item (session damping made visible, gently).
        final pages = <Object?>[...s.clipFeed];
        final calmIx = s.clipFeed.indexWhere((c) => c.damped);
        if (calmIx >= 0) pages.insert(calmIx, null);
        return PageView.builder(
          controller: _page,
          scrollDirection: Axis.vertical,
          itemCount: pages.length,
          onPageChanged: _onPage,
          itemBuilder: (context, i) {
            final p = pages[i];
            if (p == null) return const CalmCard(key: ValueKey('calm'));
            final item = p as ContentItem;
            return ClipPage(
              key: ValueKey(item.id),
              item: item,
              author: s.authors[item.authorId]!,
              store: s,
              active: i == _index,
              showProbe: i > 0 && i % 30 == 15,
            );
          },
        );
      },
    );
  }
}

class ClipPage extends StatefulWidget {
  final ContentItem item;
  final Author author;
  final Store store;
  final bool active;
  final bool showProbe;
  const ClipPage({super.key, required this.item, required this.author, required this.store, required this.active, this.showProbe = false});

  @override
  State<ClipPage> createState() => _ClipPageState();
}

class _ClipPageState extends State<ClipPage> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _expanded = false;
  bool _loved = false;
  Timer? _completeTimer;
  bool _probeAnswered = false;

  ContentItem get item => widget.item;
  Store get s => widget.store;

  @override
  void initState() {
    super.initState();
    try {
      if (item.clipFile != null) {
        _c = VideoPlayerController.file(io.File(item.clipFile!));
      } else if (item.clipAsset != null) {
        _c = VideoPlayerController.asset(item.clipAsset!);
      }
      final c = _c;
      if (c != null) {
        c.setLooping(true).catchError((_) {});
        c.initialize().then((_) {
          if (!mounted) return;
          setState(() => _ready = true);
          if (widget.active) {
            _c?.play().catchError((_) {});
          }
        }).catchError((_) {
          // Codec/init failure: the poster stays, the app stays alive.
        });
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(ClipPage old) {
    super.didUpdateWidget(old);
    if (_c == null || !_ready) return;
    if (widget.active && !_c!.value.isPlaying) {
      _c!.play().catchError((_) {});
      _armComplete();
    } else if (!widget.active && _c!.value.isPlaying) {
      _c!.pause().catchError((_) {});
      _completeTimer?.cancel();
    }
  }

  void _armComplete() {
    _completeTimer?.cancel();
    final dur = _c!.value.duration;
    if (dur.inMilliseconds > 0) {
      _completeTimer = Timer(dur, () {
        if (mounted && widget.active) s.signal(item, 'complete');
      });
    }
  }

  @override
  void dispose() {
    _completeTimer?.cancel();
    _c?.dispose();
    super.dispose();
  }

  void _doubleTapLike() {
    if (!s.liked.contains(item.id)) s.toggleLike(item);
    setState(() => _loved = true);
    Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _loved = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final liked = s.liked.contains(item.id);
    final saved = s.saved.contains(item.id);
    return GestureDetector(
      onTap: () {
        if (_c == null || !_ready) return;
        (_c!.value.isPlaying ? _c!.pause() : _c!.play()).catchError((_) {});
        setState(() {});
      },
      onDoubleTap: _doubleTapLike,
      onLongPress: () => _notInterestedSheet(context),
      child: Container(
        color: Colors.black,
        child: Stack(fit: StackFit.expand, children: [
          // poster under video for instant paint
          if (item.posterAsset != null)
            Image.asset(item.posterAsset!, fit: BoxFit.cover,
              errorBuilder: (_, e, s2) => Container(color: Mj.card)),
          if (_ready && _c != null)
            SizedBox.expand(child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: _c!.value.size.width,
                height: _c!.value.size.height,
                child: VideoPlayer(_c!)))),
          if (!_ready)
            const Center(child: SizedBox(width: 34, height: 34,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: Mj.amber))),
          // top fade + brand
          const Positioned(top: 0, left: 0, right: 0, height: 110,
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Colors.black54, Colors.transparent])))),
          // bottom fade
          const Positioned(bottom: 0, left: 0, right: 0, height: 220,
            child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
              begin: Alignment.bottomCenter, end: Alignment.topCenter,
              colors: [Colors.black87, Colors.transparent])))),
          if (_loved)
            const Center(child: Icon(Icons.favorite, color: Mj.rose, size: 96)),
          if (widget.showProbe && !_probeAnswered && widget.active)
            Center(child: ProbeCard(item: item, onAnswer: (worth) {
              s.probe(item, worth);
              setState(() => _probeAnswered = true);
            })),
          // action rail (end side = left in RTL)
          Positioned(
            bottom: 90, right: 0, left: 0,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  InkWell(
                    onTap: () {
                      s.signal(item, 'profile');
                      Navigator.push(context, mjRoute(ProfileScreen(store: s, author: widget.author)));
                    },
                    child: Row(children: [
                      Avatar(widget.author, radius: 21),
                      const SizedBox(width: 10),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(widget.author.name, style: Mj.h(size: 15)),
                        Text(widget.author.handle, style: const TextStyle(
                          fontFamily: Mj.body, color: Mj.sub, fontSize: 12)),
                      ]),
                      const SizedBox(width: 10),
                      if (!widget.author.followedByMe && widget.author.id != 'me')
                        _FollowChip(onTap: () => s.toggleFollow(widget.author)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () {
                      setState(() => _expanded = !_expanded);
                      if (_expanded) s.signal(item, 'expand');
                    },
                    child: Text(item.text,
                      maxLines: _expanded ? 8 : 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: Mj.body, fontSize: 14.5,
                        height: 1.5, color: Mj.ink,
                        shadows: [Shadow(blurRadius: 8, color: Colors.black87)])),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    const Icon(Icons.tag, size: 14, color: Mj.teal),
                    Text(Topics.list[item.topic], style: const TextStyle(
                      fontFamily: Mj.body, color: Mj.teal, fontSize: 12.5)),
                    const SizedBox(width: 12),
                    Text(s.fmtTime(item.createdAt), style: const TextStyle(
                      fontFamily: Mj.body, color: Mj.sub, fontSize: 12)),
                  ]),
                ]),
              )),
              Column(children: [
                CountLabel(
                  liked ? Icons.favorite : Icons.favorite_border,
                  s.fmtCount(item.likes),
                  color: liked ? Mj.rose : Mj.ink,
                  onTap: () => s.toggleLike(item)),
                CountLabel(Icons.chat_bubble_outline, '${item.commentsList.length}',
                  onTap: () => showCommentsSheet(context, s, item)),
                CountLabel(Icons.repeat, s.fmtCount(item.reposts),
                  color: s.reposted.contains(item.id) ? Mj.teal : Mj.ink,
                  onTap: () { s.repost(item); mjSnack(context, 'اتعملت إعادة نشر'); }),
                CountLabel(
                  saved ? Icons.bookmark : Icons.bookmark_border,
                  s.fmtCount(item.saves),
                  color: saved ? Mj.amber : Mj.ink,
                  onTap: () => s.toggleSave(item)),
                CountLabel(Icons.ios_share, 'مشاركة',
                  onTap: () { s.share(item); mjSnack(context, 'المشاركة بتتم ند لند — جاية قريب'); }),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  void _notInterestedSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 10),
        Container(width: 40, height: 4, decoration: BoxDecoration(
          color: Mj.faint, borderRadius: BorderRadius.circular(2))),
        ListTile(
          leading: const Icon(Icons.visibility_off_outlined, color: Mj.sub),
          title: const Text('مش مهتم بالمحتوى ده',
            style: TextStyle(fontFamily: Mj.body, color: Mj.ink)),
          onTap: () {
            Navigator.pop(context);
            s.notInterested(item);
            mjSnack(context, 'تمام، هنقلل المحتوى ده');
          }),
        ListTile(
          leading: const Icon(Icons.person_off_outlined, color: Mj.sub),
          title: Text('إخفاء كل محتوى ${widget.author.name}',
            style: const TextStyle(fontFamily: Mj.body, color: Mj.ink)),
          onTap: () {
            Navigator.pop(context);
            s.ranker.blocked.add(widget.author.id);
            s.notInterested(item);
            mjSnack(context, 'اتخفى محتوى ${widget.author.name}');
          }),
        const SizedBox(height: 8),
      ])),
    );
  }
}

class _FollowChip extends StatelessWidget {
  final VoidCallback onTap;
  const _FollowChip({required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: Mj.amber, borderRadius: BorderRadius.circular(999)),
        child: const Text('تابِع', style: TextStyle(
          fontFamily: Mj.display, fontWeight: FontWeight.w700,
          color: Color(0xFF1A1206), fontSize: 13)),
      ),
    );
  }
}


/// One-tap satisfaction probe the ranker asks occasionally (every ~30th clip).
/// Answers feed the hidden satisfaction model directly.
class ProbeCard extends StatelessWidget {
  final ContentItem item;
  final ValueChanged<bool> onAnswer;
  const ProbeCard({super.key, required this.item, required this.onAnswer});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 40),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      decoration: BoxDecoration(
        color: Mj.card.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Mj.line),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('المقطع ده يستاهل وقتك؟',
          style: TextStyle(fontFamily: Mj.display, fontSize: 18, color: Mj.ink)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _ProbeBtn(icon: Icons.thumb_up_alt_rounded, label: 'أيوه',
            color: Mj.teal, onTap: () => onAnswer(true)),
          _ProbeBtn(icon: Icons.thumb_down_alt_rounded, label: 'لأ',
            color: Mj.rose, onTap: () => onAnswer(false)),
        ]),
      ]),
    );
  }
}

class _ProbeBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ProbeBtn({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Column(children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(fontFamily: Mj.body, fontSize: 13, color: color)),
        ]),
      ),
    );
  }
}
