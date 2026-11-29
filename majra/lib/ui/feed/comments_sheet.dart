import 'package:flutter/material.dart';
import '../../data/store.dart';
import '../../models.dart';
import '../../theme.dart';
import '../common/widgets.dart';

void showCommentsSheet(BuildContext context, Store s, ContentItem item) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _CommentsSheet(store: s, item: item),
    ),
  );
}

class _CommentsSheet extends StatefulWidget {
  final Store store;
  final ContentItem item;
  const _CommentsSheet({required this.store, required this.item});

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final _ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final item = widget.item;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.62,
      child: Column(children: [
        const SizedBox(height: 10),
        Container(width: 40, height: 4, decoration: BoxDecoration(
          color: Mj.faint, borderRadius: BorderRadius.circular(2))),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Text('التعليقات (${item.commentsList.length})', style: Mj.h(size: 17)),
        ),
        const Divider(),
        Expanded(
          child: item.commentsList.isEmpty
              ? const Center(child: Text('مفيش تعليقات لسه — كون أول واحد',
                  style: TextStyle(fontFamily: Mj.body, color: Mj.sub)))
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: item.commentsList.length,
                  separatorBuilder: (_, i) => const SizedBox(height: 14),
                  itemBuilder: (_, i) {
                    final c = item.commentsList[i];
                    final a = s.authors[c.authorId] ?? s.me;
                    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Avatar(a, radius: 16),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(a.name, style: const TextStyle(fontFamily: Mj.body,
                            fontWeight: FontWeight.w700, fontSize: 13, color: Mj.ink)),
                          const SizedBox(width: 8),
                          Text(s.fmtTime(c.createdAt), style: const TextStyle(
                            fontFamily: Mj.body, fontSize: 11, color: Mj.faint)),
                        ]),
                        const SizedBox(height: 3),
                        Text(c.text, style: const TextStyle(fontFamily: Mj.body,
                          fontSize: 13.5, color: Mj.ink, height: 1.45)),
                      ])),
                    ]);
                  }),
        ),
        const Divider(),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(children: [
              Expanded(child: TextField(
                controller: _ctrl,
                textInputAction: TextInputAction.send,
                onSubmitted: _send,
                decoration: const InputDecoration(
                  hintText: 'اكتب تعليق…',
                  contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
              )),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => _send(_ctrl.text),
                icon: const Icon(Icons.send_rounded, color: Mj.amber)),
            ]),
          ),
        ),
      ]),
    );
  }

  void _send(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    widget.store.addComment(widget.item, t);
    _ctrl.clear();
    setState(() {});
  }
}
