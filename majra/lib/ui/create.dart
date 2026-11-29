import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../data/store.dart';
import '../theme.dart';
import 'create/record_screen.dart';

/// Create hub: text post composer + clip capture (camera or gallery).
class CreateScreen extends StatefulWidget {
  final Store store;
  const CreateScreen({super.key, required this.store});

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  final _ctrl = TextEditingController();
  static const _max = 500;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('انشر', style: Mj.h(size: 22)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _BigAction(
              icon: Icons.videocam_outlined, label: 'صوّر مقطع',
              color: Mj.rose,
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => RecordScreen(store: widget.store))))),
            const SizedBox(width: 12),
            Expanded(child: _BigAction(
              icon: Icons.video_library_outlined, label: 'ارفع من المعرض',
              color: Mj.teal,
              onTap: _pickFromGallery)),
          ]),
          const SizedBox(height: 16),
          Text('أو اكتب منشور', style: Mj.h(size: 15, color: Mj.sub)),
          const SizedBox(height: 10),
          Expanded(child: TextField(
            controller: _ctrl,
            maxLines: null, expands: true,
            textAlignVertical: TextAlignVertical.top,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontFamily: Mj.body, fontSize: 16, height: 1.7, color: Mj.ink),
            decoration: const InputDecoration(
              hintText: 'قول اللي في دماغك…',
              contentPadding: EdgeInsets.all(16),
            ),
          )),
          const SizedBox(height: 12),
          Row(children: [
            Text('${_ctrl.text.length}/$_max', style: const TextStyle(
              fontFamily: Mj.body, color: Mj.faint, fontSize: 12)),
            const Spacer(),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Mj.amber, foregroundColor: const Color(0xFF1A1206),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
              onPressed: _ctrl.text.trim().isEmpty || _ctrl.text.length > _max
                  ? null
                  : () {
                      widget.store.addPost(_ctrl.text.trim());
                      _ctrl.clear();
                      setState(() {});
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('اتنشر ✅')),
                      );
                    },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('انشر', style: TextStyle(fontFamily: Mj.display,
                fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final file = await picker.pickVideo(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => ClipPublishScreen(store: widget.store, videoPath: file.path)));
  }
}

class _BigAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _BigAction({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: Mj.card, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Mj.line)),
        child: Column(children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(fontFamily: Mj.display,
            fontWeight: FontWeight.w700, fontSize: 14, color: color)),
        ]),
      ),
    );
  }
}
