import 'package:flutter/material.dart';

import 'village_board_layout.dart';
import 'village_reply_field.dart';

/// A dedicated route for reading and replying to a Village conversation.
class VillageConversationPage extends StatefulWidget {
  const VillageConversationPage({
    super.key,
    required this.currentHandle,
    required this.discussionBuilder,
    required this.onSubmit,
  });

  final String currentHandle;
  final Widget Function(BuildContext context, VoidCallback refresh) discussionBuilder;
  /// Returns an error message, or null once the reply is safely posted.
  final Future<String?> Function(String text, bool anonymous) onSubmit;

  @override
  State<VillageConversationPage> createState() => _VillageConversationPageState();
}

class _VillageConversationPageState extends State<VillageConversationPage> {
  static const _cream = Color(0xFFFFFAF1);
  static const _sage = Color(0xFF355C3B);
  static const _line = Color(0xFFE3D8C9);
  final _controller = TextEditingController();
  final _discussionScroll = ScrollController();
  bool _anonymous = false;
  bool _posting = false;

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    _discussionScroll.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_posting) return;
    final text = _controller.text.trim();
    if (text.isEmpty || text.runes.length > villageReplyMaxLength) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text.isEmpty
            ? 'Write a reply first.'
            : 'Please keep your reply to 2,000 characters.'),
      ));
      return;
    }
    setState(() => _posting = true);
    String? error;
    try {
      error = await widget.onSubmit(text, _anonymous);
    } on Object {
      error = 'Could not post your reply. Please try again.';
    }
    if (!mounted) return;
    setState(() => _posting = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    _controller.clear();
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _discussionScroll.hasClients) {
        _discussionScroll.animateTo(
          _discussionScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Your reply was posted.')),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _cream,
    appBar: AppBar(
      backgroundColor: _cream,
      foregroundColor: _sage,
      leading: const BackButton(),
      title: const Text('Conversation'),
      centerTitle: true,
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                Expanded(
                  child: ListView(
                    key: const ValueKey('conversation-discussion'),
                    controller: _discussionScroll,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [widget.discussionBuilder(context, _refresh)],
                  ),
                ),
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: _cream,
                    border: Border(top: BorderSide(color: _line)),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: constraints.maxHeight * .56),
                    child: SingleChildScrollView(
                      key: const ValueKey('conversation-composer'),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          VillageReplyField(
                            fieldKey: const ValueKey('conversation-reply-field'),
                            useSafariConversationEditor: true,
                            controller: _controller,
                            enabled: !_posting,
                            minLines: 2,
                            maxLines: 5,
                            maxLength: villageReplyMaxLength,
                            decoration: InputDecoration(
                              hintText: 'Reply with kindness…',
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: .62),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                          SwitchListTile.adaptive(
                            key: const ValueKey('anonymous-reply-toggle'),
                            value: _anonymous,
                            onChanged: _posting ? null : (value) => setState(() => _anonymous = value),
                            activeColor: _sage,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 2),
                            title: const Text('Reply anonymously'),
                            subtitle: Text(
                              _anonymous
                                  ? 'Your name and profile stay hidden.'
                                  : 'Replying as ${widget.currentHandle}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: _posting ? null : _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: _sage,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            icon: _posting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.chat_bubble_outline_rounded),
                            label: Text(_posting
                                ? 'Posting…'
                                : _anonymous
                                    ? 'Post Anonymous Reply'
                                    : 'Post as ${widget.currentHandle}'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
