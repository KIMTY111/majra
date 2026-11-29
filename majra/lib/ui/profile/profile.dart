import 'package:flutter/material.dart';
import '../../data/store.dart';
import '../../models.dart';
import '../../theme.dart';
import '../common/widgets.dart';
import '../timeline/timeline.dart';
import 'network_card.dart';

class ProfileScreen extends StatelessWidget {
  final Store store;
  final Author author;
  const ProfileScreen({super.key, required this.store, required this.author});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final a = store.authors[author.id] ?? author;
          final clips = store.clipsOf(a.id);
          final posts = store.postsOf(a.id);
          final isMe = a.id == 'me';
          return CustomScrollView(slivers: [
            SliverAppBar(
              pinned: true, expandedHeight: 8,
              title: Text(a.name),
            ),
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Avatar(a, radius: 38),
                  const Spacer(),
                  _Stat('متابِعون', store.fmtCount(a.followers)),
                  const SizedBox(width: 22),
                  _Stat('منشورات', '${posts.length + clips.length}'),
                ]),
                const SizedBox(height: 12),
                Text(a.name, style: Mj.h(size: 20)),
                Text(a.handle, style: const TextStyle(
                  fontFamily: Mj.body, color: Mj.faint, fontSize: 13)),
                const SizedBox(height: 8),
                Text(a.bio, style: const TextStyle(fontFamily: Mj.body,
                  color: Mj.sub, fontSize: 13.5, height: 1.5)),
                const SizedBox(height: 14),
                if (!isMe)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: a.followedByMe ? Mj.cardSoft : Mj.amber,
                        foregroundColor: a.followedByMe ? Mj.ink : const Color(0xFF1A1206),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        textStyle: const TextStyle(fontFamily: Mj.display,
                          fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      onPressed: () => store.toggleFollow(a),
                      child: Text(a.followedByMe ? 'بتتابعه ✓' : 'تابِع'),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Mj.ink, side: const BorderSide(color: Mj.line),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () => _editProfile(context),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('عدّل حسابك',
                        style: TextStyle(fontFamily: Mj.display,
                          fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                  ),
                if (isMe && store.gossip != null) ...[
                  NetworkCard(gossip: store.gossip!),
                  const SizedBox(height: 18),
                ] else
                  const SizedBox(height: 18),
                if (clips.isNotEmpty) ...[
                  Text('المقاطع', style: Mj.h(size: 16, color: Mj.sub)),
                  const SizedBox(height: 10),
                  GridView.builder(
                    shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3, mainAxisSpacing: 4, crossAxisSpacing: 4,
                      childAspectRatio: 9 / 14),
                    itemCount: clips.length,
                    itemBuilder: (_, i) => ClipRoundedRect(
                      radius: 10,
                      child: Stack(fit: StackFit.expand, children: [
                        if (clips[i].posterAsset != null)
                          Image.asset(clips[i].posterAsset!, fit: BoxFit.cover,
                            errorBuilder: (_, e, s2) => Container(color: Mj.card))
                        else
                          Container(color: Mj.card),
                        Positioned(bottom: 6, right: 6, child: Row(children: [
                          const Icon(Icons.play_arrow, size: 14, color: Colors.white),
                          Text(store.fmtCount(clips[i].likes), style: const TextStyle(
                            fontFamily: Mj.body, fontSize: 11, color: Colors.white,
                            shadows: [Shadow(blurRadius: 4, color: Colors.black)])),
                        ])),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (posts.isNotEmpty)
                  Text('المنشورات', style: Mj.h(size: 16, color: Mj.sub)),
              ]),
            )),
            SliverList.builder(
              itemCount: posts.length,
              itemBuilder: (_, i) => Column(children: [
                PostCard(store: store, item: posts[i]),
                const Divider(height: 1),
              ]),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ]);
        },
      ),
    );
  }

  void _editProfile(BuildContext context) {
    final name = TextEditingController(text: store.me.name);
    final handle = TextEditingController(text: store.me.handle);
    final bio = TextEditingController(text: store.me.bio);
    showModalBottomSheet(
      context: context, isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
          left: 18, right: 18, top: 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('عدّل حسابك', style: Mj.h(size: 18)),
          const SizedBox(height: 14),
          TextField(controller: name, decoration: const InputDecoration(hintText: 'الاسم')),
          const SizedBox(height: 10),
          TextField(controller: handle, decoration: const InputDecoration(hintText: '@المعرف')),
          const SizedBox(height: 10),
          TextField(controller: bio, maxLines: 2,
            decoration: const InputDecoration(hintText: 'نبذة عنك')),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Mj.amber, foregroundColor: const Color(0xFF1A1206),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(vertical: 13)),
            onPressed: () {
              store.updateMe(
                name: name.text.trim().isEmpty ? null : name.text.trim(),
                handle: handle.text.trim().isEmpty ? null : handle.text.trim(),
                bio: bio.text.trim(),
              );
              Navigator.pop(ctx);
            },
            child: const Text('احفظ', style: TextStyle(fontFamily: Mj.display,
              fontWeight: FontWeight.w700, fontSize: 15)),
          )),
          const SizedBox(height: 18),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  const _Stat(this.label, this.value);
  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(value, style: Mj.h(size: 18)),
      Text(label, style: const TextStyle(fontFamily: Mj.body, color: Mj.sub, fontSize: 12)),
    ]);
  }
}

class ClipRoundedRect extends StatelessWidget {
  final Widget child;
  final double radius;
  const ClipRoundedRect({super.key, required this.child, this.radius = 8});
  @override
  Widget build(BuildContext context) =>
      ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
}
