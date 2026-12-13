import 'package:flutter/material.dart';
import 'docview.dart';
import 'gate.dart';
import 'models.dart';
import 'notebook_chat.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

const _gens = [
  ('briefing', 'Briefing', Icons.article_outlined),
  ('guide', 'Study guide', Icons.menu_book_outlined),
  ('faq', 'FAQ', Icons.help_outline_rounded),
  ('review', 'Cited review', Icons.format_quote_rounded),
  ('flashcards', 'Flashcards', Icons.style_outlined),
  ('quiz', 'Quiz', Icons.quiz_outlined),
  ('mindmap', 'Mind map', Icons.account_tree_outlined),
  ('sim', 'Simulation', Icons.show_chart_rounded),
];

/// Sources, searching papers, asking questions, and generating study material, all grounded in the notebook.
class StudioView extends StatefulWidget {
  const StudioView(this.store, this.nb, {super.key});
  final Store store;
  final Notebook nb;
  @override
  State<StudioView> createState() => _StudioViewState();
}

class _StudioViewState extends State<StudioView> {
  Store get s => widget.store;
  Notebook get nb => widget.nb;
  final q = TextEditingController(), pasteT = TextEditingController(), pasteB = TextEditingController();
  List<Paper> results = [];
  bool searching = false;
  String? making;
  Artifact? open;

  Future<void> _search() async {
    if (q.text.trim().isEmpty) return;
    setState(() { searching = true; results = []; });
    await guarded(context, () async { results = await OpenAlex().search(q.text.trim()); if (results.isEmpty && mounted) toast(context, 'No papers found'); });
    if (mounted) setState(() => searching = false);
  }

  void _addSource(Paper p) {
    if (nb.sources.any((x) => x.id == p.id)) return;
    nb.sources.add(p);
    s.changed();
    setState(() {});
  }

  Future<void> _generate(String kind) async {
    if (!await aiReady(context, s) || !mounted) return;
    setState(() => making = kind);
    final a = await guarded(context, () async {
      final c = Coach(Ai(s.cfg));
      switch (kind) {
        case 'flashcards': return c.flashcards(nb);
        case 'quiz': return c.quizArtifact(nb);
        case 'mindmap': return c.mindmap(nb);
        case 'sim': return c.simArtifact(nb, nb.concept.isNotEmpty ? nb.concept : nb.title);
        default: return c.document(kind, nb);
      }
    });
    if (a != null) { nb.artifacts.insert(0, a); s.changed(); open = a; }
    if (mounted) setState(() => making = null);
  }

  Future<void> _editMemory() async {
    var draft = nb.memory;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AI memory'),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Save facts for this notebook on this device. With your permission, Coach and Studio can send them to your AI provider.'),
            const SizedBox(height: 14),
            TextFormField(
              initialValue: draft,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Notebook facts',
                hintText: 'Our lab uses g = 9.8 m/s².',
              ),
              onChanged: (value) => draft = value,
            ),
            const Text('Save an empty field to remove this memory. Earlier chats and study materials keep their own copies.'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          NbBtn('Save', small: true, onTap: () => Navigator.pop(ctx, draft.trim())),
        ],
      ),
    );
    if (!mounted || result == null || result == nb.memory) return;
    await guarded(context, () => s.saveMemory(nb, result));
    if (mounted) setState(() {});
  }

  Future<void> _clearChat() async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear this notebook’s chat?'),
        content: const Text('This removes the conversation from Coach and Studio on this device. Your AI memory and notes stay saved.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          NbBtn('Clear', small: true, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (mounted && clear == true && !s.asking(nb)) {
      await guarded(context, () => s.clearChat(nb));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (open != null) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        Align(alignment: Alignment.centerLeft, child: NbBtn('Back to studio', primary: false, small: true, icon: Icons.arrow_back_rounded, onTap: () => setState(() => open = null))),
        const SizedBox(height: 16),
        Centered(max: 820, child: artifactBody(open!, onScore: (r, t) => s.log(r >= t * .7 ? 'retest_pass' : 'retest_fail', nb.concept, 'Quiz $r/$t'))),
      ]);
    }
    final wide = MediaQuery.sizeOf(context).width > 900;
    final left = _sources();
    final right = _make();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Centered(
        max: 1180,
        child: wide ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: left), const SizedBox(width: 24), Expanded(child: right)]) : Column(children: [left, const SizedBox(height: 24), right]),
      ),
    );
  }

  Widget _sources() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Lb('AI memory'),
          const SizedBox(height: 8),
          Text(nb.memory.isEmpty
              ? 'Save facts for Coach and Studio to use in this notebook.'
              : nb.memory, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 12),
          NbBtn(nb.memory.isEmpty ? 'Add memory' : 'Edit memory', small: true, icon: Icons.edit_outlined, onTap: _editMemory),
        ])),
        const SizedBox(height: 20),
        Text('Sources', style: serif(30)),
        const SizedBox(height: 4),
        const Text('Studio uses your sources, notes and saved memory.', style: TextStyle(color: C.mute, height: 1.4)),
        const SizedBox(height: 14),
        NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Lb('Find papers'),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: NbField(controller: q, hint: 'Search millions of papers', onSubmitted: (_) => _search())), const SizedBox(width: 8), NbBtn('Search', busy: searching, onTap: _search)]),
          for (final p in results.take(8)) Padding(padding: const EdgeInsets.only(top: 10), child: NbRow(
            onTap: () => showPaper(context, p),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)), Text(p.meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.mute, fontSize: 12.5))])),
              const SizedBox(width: 8),
              nb.sources.any((x) => x.id == p.id) ? const Icon(Icons.check_circle_rounded, color: C.green) : NbBtn('Add', small: true, onTap: () => _addSource(p)),
            ]),
          )),
        ])),
        const SizedBox(height: 16),
        NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Lb('Paste text'),
          const SizedBox(height: 8),
          NbField(controller: pasteT, hint: 'Title'),
          const SizedBox(height: 8),
          NbField(controller: pasteB, hint: 'Paste an article, lecture notes or an abstract', lines: 4),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: NbBtn('Add as source', small: true, onTap: () {
            if (pasteB.text.trim().length < 40) { toast(context, 'Paste a little more text'); return; }
            _addSource(Paper(id: newId('tx'), title: pasteT.text.trim().isEmpty ? 'Pasted text' : pasteT.text.trim(), abstract: pasteB.text.trim(), kind: 'note'));
            pasteT.clear(); pasteB.clear();
          })),
        ])),
        const SizedBox(height: 16),
        for (final p in nb.sources) Padding(padding: const EdgeInsets.only(bottom: 10), child: NbRow(
          onTap: () => showPaper(context, p),
          child: Row(children: [Expanded(child: Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))), IconButton(tooltip: 'Remove', onPressed: () { nb.sources.remove(p); s.changed(); setState(() {}); }, icon: const Icon(Icons.close_rounded, size: 20))]),
        )),
      ]);

  Widget _make() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Make something', style: serif(30)),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final g in _gens) SizedBox(width: 150, child: NbBtn(making == g.$1 ? 'Working…' : g.$2, primary: false, icon: g.$3, busy: making == g.$1, onTap: making == null ? () => _generate(g.$1) : null)),
        ]),
        const SizedBox(height: 24),
        Text('Ask your sources', style: serif(26)),
        const SizedBox(height: 10),
        NotebookHistory(s, nb),
        AskBar(s, nb),
        ListenableBuilder(
          listenable: s,
          builder: (_, _) => nb.chat.isEmpty ? const SizedBox.shrink() : Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: s.asking(nb) ? null : _clearChat, child: const Text('Clear chat')),
          ),
        ),
        if (nb.artifacts.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Saved', style: serif(26)),
          const SizedBox(height: 10),
          for (final a in nb.artifacts) Padding(padding: const EdgeInsets.only(bottom: 10), child: NbRow(onTap: () => setState(() => open = a), child: Row(children: [Expanded(child: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700))), Text(a.kind, style: const TextStyle(color: C.mute)), IconButton(tooltip: 'Delete', onPressed: () { nb.artifacts.remove(a); s.changed(); setState(() {}); }, icon: const Icon(Icons.delete_outline_rounded, size: 20))]))),
        ],
      ]);
}
