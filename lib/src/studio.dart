import 'package:flutter/material.dart';
import 'docview.dart';
import 'gate.dart';
import 'models.dart';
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
  final q = TextEditingController(), ask = TextEditingController(), pasteT = TextEditingController(), pasteB = TextEditingController();
  List<Paper> results = [];
  bool searching = false, asking = false;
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
    if (!await aiReady(context, s)) return;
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

  Future<void> _ask() async {
    final text = ask.text.trim();
    if (text.isEmpty || asking) return;
    if (!await aiReady(context, s)) return;
    ask.clear();
    nb.chat.add(Msg('user', text));
    setState(() => asking = true);
    final m = await guarded(context, () => Coach(Ai(s.cfg)).ask(nb, text));
    if (m != null) nb.chat.add(m);
    s.changed();
    if (mounted) setState(() => asking = false);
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
        Text('Sources', style: serif(30)),
        const SizedBox(height: 4),
        const Text('Everything the AI says here is built only from these and your own notes.', style: TextStyle(color: C.mute, height: 1.4)),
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
        for (final m in nb.chat.takeLast(8)) Padding(padding: const EdgeInsets.only(bottom: 10), child: NbCard(shadow: false, color: m.role == 'user' ? C.slip : C.panel, padding: const EdgeInsets.all(14), child: m.role == 'user' ? Text(m.text, style: const TextStyle(fontWeight: FontWeight.w600)) : Cited(m.text, m.refs, style: const TextStyle(fontSize: 15, height: 1.6)))),
        if (asking) const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: C.ink))),
        Row(children: [Expanded(child: NbField(controller: ask, hint: 'Ask a question', onSubmitted: (_) => _ask())), const SizedBox(width: 8), NbBtn('', icon: Icons.arrow_upward_rounded, onTap: asking ? null : _ask)]),
        if (nb.artifacts.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Saved', style: serif(26)),
          const SizedBox(height: 10),
          for (final a in nb.artifacts) Padding(padding: const EdgeInsets.only(bottom: 10), child: NbRow(onTap: () => setState(() => open = a), child: Row(children: [Expanded(child: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700))), Text(a.kind, style: const TextStyle(color: C.mute)), IconButton(tooltip: 'Delete', onPressed: () { nb.artifacts.remove(a); s.changed(); setState(() {}); }, icon: const Icon(Icons.delete_outline_rounded, size: 20))]))),
        ],
      ]);
}
