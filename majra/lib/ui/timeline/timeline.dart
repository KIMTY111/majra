import 'package:flutter/material.dart';
import '../../data/store.dart';
import '../../models.dart';
import '../../theme.dart';
import '../common/widgets.dart';
import '../profile/profile.dart';
import '../feed/comments_sheet.dart';

/// X-style text timeline with a For You / Following split. For You runs
/// through the hidden ranker; Following is pure reverse-chronological.
class TimelineScreen extends StatefulWidget {
  final Store store;
  const TimelineScreen({super.key, required this.store});

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        const TabBar(
          labelColor: Mj.ink, unselectedLabelColor: Mj.sub,
          indicatorColor: Mj.amber, indicatorWeight: 3,
          labelStyle: TextStyle(fontFamily: Mj.display, fontWeight: FontWeight.w700, fontSize: 16),
          tabs: [Tab(text: 'لك'), Tab(text: 'بتتابعهم')],
        ),
        Expanded(child: TabBarView(children: [
          _ForYouTab(store: widget.store),
          _FollowingTab(store: widget.store),
        ])),
      ]),
    );
  }
}

class _ForYouTab extends StatelessWidget {
  final Store store;
  const _ForYouTab({required this.store});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => RefreshIndicator(
        color: Mj.amber, backgroundColor: Mj.surface,
        onRefresh: () async => store.refillPostFeed(),
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: store.postFeed.length,
          separatorBuilder: (_, i) => const Divider(height: 1),
          itemBuilder: (_, i) => PostCard(store: store, item: store.postFeed[i]),
        ),
      ),
    );
  }
}

class _FollowingTab extends StatelessWidget {
  final Store store;
  const _FollowingTab({required this.store});
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final feed = store.followingTimeline;
        if (feed.isEmpty) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.people_outline, color: Mj.faint, size: 46),
              const SizedBox(height: 14),
              Text('لسه مش بتتابع حد', style: Mj.h(size: 18, color: Mj.sub)),
              const SizedBox(height: 8),
              const Text('تابع ناس من تبويب «لك» وهتشوف منشوراتهم هنا بالترتيب الزمني',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: Mj.body, color: Mj.faint, height: 1.6)),
            ]),
          ));
        }
        return ListView.separated(
          itemCount: feed.length,
          separatorBuilder: (_, i) => const Divider(height: 1),
          itemBuilder: (_, i) => PostCard(store: store, item: feed[i]),
        );
      },
    );
  }
}

class PostCard extends StatelessWidget {
  final Store store;
  final ContentItem item;
  const PostCard({super.key, required this.store, required this.item});

  @override
  Widget build(BuildContext context) {
    final a = store.authors[item.authorId] ?? store.me;
    final liked = store.liked.contains(item.id);
    final saved = store.saved.contains(item.id);
    final reposted = store.reposted.contains(item.id);
    return InkWell(
      onTap: () {
        store.signal(item, 'dwell');
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => PostThreadScreen(store: store, item: item)));
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => ProfileScreen(store: store, author: a))),
            child: Avatar(a, radius: 22)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(a.name, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: Mj.body, fontWeight: FontWeight.w700,
                  fontSize: 14.5, color: Mj.ink))),
              const SizedBox(width: 6),
              Flexible(child: Text(a.handle, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: Mj.body, fontSize: 12.5, color: Mj.faint))),
              const SizedBox(width: 6),
              Text('· ${store.fmtTime(item.createdAt)}',
                style: const TextStyle(fontFamily: Mj.body, fontSize: 12, color: Mj.faint)),
            ]),
            const SizedBox(height: 5),
            Text(item.text, style: const TextStyle(fontFamily: Mj.body,
              fontSize: 14.5, height: 1.6, color: Mj.ink)),
            const SizedBox(height: 6),
            Row(children: [
              const Icon(Icons.tag, size: 12, color: Mj.teal),
              Text(Topics.list[item.topic], style: const TextStyle(
                fontFamily: Mj.body, fontSize: 11.5, color: Mj.teal)),
            ]),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _Action(icon: Icons.chat_bubble_outline, count: item.commentsList.length,
                onTap: () => showCommentsSheet(context, store, item)),
              _Action(icon: Icons.repeat, count: item.reposts,
                active: reposted, activeColor: Mj.teal,
                onTap: () => store.repost(item)),
              _Action(icon: liked ? Icons.favorite : Icons.favorite_border, count: item.likes,
                active: liked, activeColor: Mj.rose,
                onTap: () => store.toggleLike(item)),
              _Action(icon: saved ? Icons.bookmark : Icons.bookmark_border, count: item.saves,
                active: saved, activeColor: Mj.amber,
                onTap: () => store.toggleSave(item)),
              _Action(icon: Icons.ios_share, count: -1,
                onTap: () { store.share(item); mjSnack(context, 'المشاركة بتتم ند لند — جاية قريب'); }),
            ]),
          ])),
        ]),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final int count;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;
  const _Action({required this.icon, required this.count, required this.onTap,
    this.active = false, this.activeColor = Mj.amber});

  @override
  Widget build(BuildContext context) {
    final c = active ? activeColor : Mj.sub;
    return InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: c),
          if (count >= 0) ...[
            const SizedBox(width: 5),
            Text('$count', style: TextStyle(fontFamily: Mj.body, fontSize: 12, color: c)),
          ],
        ]),
      ),
    );
  }
}

class PostThreadScreen extends StatelessWidget {
  final Store store;
  final ContentItem item;
  const PostThreadScreen({super.key, required this.store, required this.item});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المنشور')),
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final a = store.authors[item.authorId] ?? store.me;
          return ListView(children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(a, radius: 24),
                  const SizedBox(width: 10),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.name, style: Mj.h(size: 16)),
                    Text(a.handle, style: const TextStyle(
                      fontFamily: Mj.body, color: Mj.faint, fontSize: 12.5)),
                  ]),
                ]),
                const SizedBox(height: 14),
                Text(item.text, style: const TextStyle(fontFamily: Mj.body,
                  fontSize: 17, height: 1.7, color: Mj.ink)),
                const SizedBox(height: 10),
                Text(store.fmtTime(item.createdAt), style: const TextStyle(
                  fontFamily: Mj.body, color: Mj.faint, fontSize: 12.5)),
              ]),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text('الردود (${item.commentsList.length})', style: Mj.h(size: 15, color: Mj.sub)),
            ),
            for (final c in item.commentsList)
              ListTile(
                leading: Avatar(store.authors[c.authorId] ?? store.me, radius: 17),
                title: Text((store.authors[c.authorId] ?? store.me).name,
                  style: const TextStyle(fontFamily: Mj.body, fontWeight: FontWeight.w700,
                    fontSize: 13, color: Mj.ink)),
                subtitle: Text(c.text, style: const TextStyle(
                  fontFamily: Mj.body, fontSize: 13.5, color: Mj.ink, height: 1.4)),
                trailing: Text(store.fmtTime(c.createdAt),
                  style: const TextStyle(fontFamily: Mj.body, color: Mj.faint, fontSize: 11)),
              ),
          ]);
        },
      ),
      floatingActionButton: FloatingActionButton.small(
        backgroundColor: Mj.amber, foregroundColor: const Color(0xFF1A1206),
        onPressed: () => showCommentsSheet(context, store, item),
        child: const Icon(Icons.add_comment_outlined),
      ),
    );
  }
}
