import 'package:flutter/material.dart';

import 'docview.dart';
import 'gate.dart';
import 'models.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

class NotebookHistory extends StatelessWidget {
  const NotebookHistory(this.store, this.nb, {super.key});
  final Store store;
  final Notebook nb;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nb.chat.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Coach and Studio share this chat. Your AI provider can use the last six messages for follow-up questions.',
              style: TextStyle(color: C.mute),
            ),
          ),
        for (final m in nb.chat.takeLast(8))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NbCard(
              shadow: false,
              color: m.role == 'user' ? C.slip : C.panel,
              padding: const EdgeInsets.all(14),
              child: m.role == 'user'
                  ? Text(
                      m.text,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    )
                  : Cited(
                      m.text,
                      m.refs,
                      style: const TextStyle(fontSize: 15, height: 1.6),
                    ),
            ),
          ),
        if (store.asking(nb)) const LinearProgressIndicator(),
      ],
    ),
  );
}

class AskBar extends StatefulWidget {
  const AskBar(
    this.store,
    this.nb, {
    super.key,
    this.only,
    this.onAsk,
    this.onVisualize,
    this.busy = false,
  });
  final Store store;
  final Notebook nb;
  final Set<String>? only;
  final VoidCallback? onAsk;
  final Future<void> Function(String)? onVisualize;
  final bool busy;

  @override
  State<AskBar> createState() => _AskBarState();
}

class _AskBarState extends State<AskBar> {
  final input = TextEditingController();

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = input.text.trim();
    final store = widget.store;
    final nb = widget.nb;
    if (text.isEmpty || widget.busy || store.asking(nb)) return;
    if (widget.onVisualize != null) {
      input.clear();
      await widget.onVisualize!(text);
      return;
    }
    if (!await aiReady(context, store) || !mounted) return;
    widget.onAsk?.call();
    final saved = await guarded(
      context,
      () => store.askNotebook(nb, text, only: widget.only),
    );
    if (mounted && saved == true && input.text.trim() == text) input.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => Row(
      children: [
        Expanded(
          child: NbField(
            controller: input,
            hint: widget.onVisualize == null
                ? 'Ask about your notes and sources'
                : 'Say what to visualise',
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: widget.onVisualize == null ? 'Ask' : 'Visualize',
          child: NbBtn(
            '',
            icon: Icons.arrow_upward_rounded,
            onTap: widget.busy || widget.store.asking(widget.nb)
                ? null
                : _submit,
          ),
        ),
      ],
    ),
  );
}
