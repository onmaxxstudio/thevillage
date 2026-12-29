import 'package:ask_the_village/widgets/village_reply_field.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

// Browser-only fixture: uses the real conversation reply widget and records
// its controller value so Playwright can verify native-to-Flutter draft sync.
void main() => runApp(const MaterialApp(home: _ReplyFixture()));

class _ReplyFixture extends StatefulWidget {
  const _ReplyFixture();

  @override
  State<_ReplyFixture> createState() => _ReplyFixtureState();
}

class _ReplyFixtureState extends State<_ReplyFixture> {
  final controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    controller.addListener(_changed);
    web.document.body!.setAttribute('data-reply-draft', '');
  }

  void _changed() {
    web.document.body!.setAttribute('data-reply-draft', controller.text);
    // Simulate a live conversation refresh after every edit.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFFFAF1),
    appBar: AppBar(title: const Text('Conversation')),
    body: SafeArea(child: Column(children: [
      const Expanded(child: Center(child: Text('A Village question'))),
      Padding(
        padding: const EdgeInsets.all(20),
        child: VillageReplyField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          maxLength: 2000,
          useSafariConversationEditor: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            hintText: 'Reply with kindness…',
          ),
        ),
      ),
      const SizedBox(height: 60),
    ])),
  );
}
