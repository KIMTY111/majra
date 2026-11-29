import 'package:flutter/material.dart';
import '../data/store.dart';
import '../models.dart';
import '../theme.dart';
import 'common/widgets.dart';

/// Direct messages. Stored locally now; delivery over the P2P transport
/// flips the pending tick when M3 lands.
class InboxScreen extends StatelessWidget {
  final Store store;
  const InboxScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final convs = store.conversations.values
            .where((c) => c.messages.isNotEmpty)
            .toList()
          ..sort((a, b) => b.messages.last.createdAt.compareTo(a.messages.last.createdAt));
        return Scaffold(
          body: convs.isEmpty
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(36),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 74, height: 74,
                      decoration: BoxDecoration(color: Mj.card,
                        borderRadius: BorderRadius.circular(22)),
                      child: const Icon(Icons.forum_outlined, color: Mj.teal, size: 36),
                    ),
                    const SizedBox(height: 18),
                    Text('مفيش رسايل لسه', style: Mj.h(size: 20)),
                    const SizedBox(height: 10),
                    const Text('ابعت أول رسالة — الرسايل بتتخزن على موبايلك وبتتوصّل ند لند من غير سيرفر.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: Mj.body, color: Mj.sub,
                        fontSize: 14, height: 1.7)),
                  ]),
                ))
              : ListView.separated(
                  itemCount: convs.length,
                  separatorBuilder: (_, i) => const Divider(height: 1, indent: 76),
                  itemBuilder: (_, i) {
                    final c = convs[i];
                    final a = store.authors[c.peerId];
                    if (a == null) return const SizedBox.shrink();
                    final last = c.messages.last;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      leading: Avatar(a, radius: 25),
                      title: Text(a.name, style: const TextStyle(fontFamily: Mj.body,
                        fontWeight: FontWeight.w700, color: Mj.ink, fontSize: 15)),
                      subtitle: Text(
                        (last.authorId == 'me' ? 'انت: ' : '') + last.text,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: Mj.body, color: Mj.sub, fontSize: 13)),
                      trailing: Text(store.fmtTime(last.createdAt),
                        style: const TextStyle(fontFamily: Mj.body, color: Mj.faint, fontSize: 11.5)),
                      onTap: () => Navigator.push(context, MaterialPageRoute(
                        builder: (_) => ChatScreen(store: store, peer: a))),
                    );
                  }),
          floatingActionButton: FloatingActionButton(
            backgroundColor: Mj.amber, foregroundColor: const Color(0xFF1A1206),
            onPressed: () => _pickPeer(context),
            child: const Icon(Icons.edit_outlined),
          ),
        );
      },
    );
  }

  void _pickPeer(BuildContext context) {
    final others = store.authors.values.where((a) => a.id != 'me').toList();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(child: ListView(
        shrinkWrap: true,
        children: [
          Padding(padding: const EdgeInsets.all(16),
            child: Text('ابعت رسالة لـ…', style: Mj.h(size: 17))),
          for (final a in others)
            ListTile(
              leading: Avatar(a, radius: 20),
              title: Text(a.name, style: const TextStyle(fontFamily: Mj.body,
                fontWeight: FontWeight.w700, color: Mj.ink)),
              subtitle: Text(a.handle, style: const TextStyle(
                fontFamily: Mj.body, color: Mj.faint, fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChatScreen(store: store, peer: a)));
              },
            ),
        ],
      )),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final Store store;
  final Author peer;
  const ChatScreen({super.key, required this.store, required this.peer});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final conv = s.conversations[widget.peer.id];
    final msgs = conv?.messages ?? <Message>[];
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Avatar(widget.peer, radius: 16),
          const SizedBox(width: 10),
          Text(widget.peer.name, style: Mj.h(size: 17)),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: msgs.isEmpty
              ? Center(child: Text('ابدأ الكلام مع ${widget.peer.name}',
                  style: const TextStyle(fontFamily: Mj.body, color: Mj.sub)))
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[msgs.length - 1 - i];
                    final mine = m.authorId == 'me';
                    return Align(
                      alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.75),
                        decoration: BoxDecoration(
                          color: mine ? Mj.amber.withValues(alpha: 0.9) : Mj.cardSoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min, children: [
                          Text(m.text, style: TextStyle(fontFamily: Mj.body,
                            fontSize: 14, height: 1.45,
                            color: mine ? const Color(0xFF1A1206) : Mj.ink)),
                          const SizedBox(height: 2),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(s.fmtTime(m.createdAt), style: TextStyle(
                              fontFamily: Mj.body, fontSize: 10,
                              color: mine ? const Color(0xAA1A1206) : Mj.faint)),
                            if (mine) ...[
                              const SizedBox(width: 4),
                              Icon(m.delivered ? Icons.done_all : Icons.schedule,
                                size: 12,
                                color: mine ? const Color(0xAA1A1206) : Mj.faint),
                            ],
                          ]),
                        ]),
                      ),
                    );
                  }),
        ),
        const Divider(height: 1),
        SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(children: [
            Expanded(child: TextField(
              controller: _ctrl,
              textInputAction: TextInputAction.send,
              onSubmitted: _send,
              decoration: const InputDecoration(
                hintText: 'اكتب رسالة…',
                contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
            )),
            const SizedBox(width: 8),
            IconButton(onPressed: () => _send(_ctrl.text),
              icon: const Icon(Icons.send_rounded, color: Mj.amber)),
          ]),
        )),
      ]),
    );
  }

  void _send(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    widget.store.sendMessage(widget.peer.id, t);
    _ctrl.clear();
    setState(() {});
  }
}
