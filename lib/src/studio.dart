import 'text_import.dart';
import 'audio.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'docview.dart';
import 'gate.dart';
import 'models.dart';
import 'services.dart';
import 'store.dart';
import 'story.dart';
import 'theme.dart';

const _gens = [
  ('briefing', 'Briefing', Icons.article_outlined),
  ('guide', 'Study guide', Icons.menu_book_outlined),
  ('faq', 'FAQ', Icons.help_outline_rounded),
  ('review', 'Cited review', Icons.format_quote_rounded),
  ('compare', 'Compare sources', Icons.compare_arrows_rounded),
  ('flashcards', 'Flashcards', Icons.style_outlined),
  ('quiz', 'Quiz', Icons.quiz_outlined),
  ('feed', 'Study feed', Icons.swipe_vertical_rounded),
  ('audio', 'Audio overview', Icons.headphones_rounded),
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
  final q = TextEditingController(),
      ask = TextEditingController(),
      pasteT = TextEditingController(),
      pasteB = TextEditingController();
  List<Paper> results = [];
  bool searching = false, asking = false, importing = false;
  final sel = <String>{}; // sources the AI should read; empty means all
  String? making;
  Artifact? open;

  Future<void> _search() async {
    if (q.text.trim().isEmpty) return;
    setState(() {
      searching = true;
      results = [];
    });
    await guarded(context, () async {
      results = await OpenAlex().search(q.text.trim());
      if (results.isEmpty && mounted) toast(context, 'No papers found');
    });
    if (mounted) setState(() => searching = false);
  }

  void _addSource(Paper p) {
    if (nb.sources.any((x) => x.id == p.id)) return;
    nb.sources.add(p);
    s.changed();
    setState(() {});
  }

  Future<void> _pdf() async {
    final f = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', ...textExtensions],
    );
    final file = f?.single;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (isTextFile(file.name)) {
      try {
        final p = importDocument(file.name, bytes);
        if (nb.sources.any((x) => x.id == p.id)) {
          toast(context, 'That file is already a source here.');
          return;
        }
        _addSource(p);
        toast(
          context,
          'Added "${p.title}" (${p.passages.length} ${p.passages.length == 1 ? 'section' : 'sections'})',
        );
      } catch (e) {
        toast(
          context,
          e is String ? e : 'Could not read that file.',
          error: true,
        );
      }
      return;
    }
    if (bytes.length > 50 * 1024 * 1024) {
      toast(context, 'PDFs can be up to 50 MB');
      return;
    }
    setState(() => importing = true);
    await Future.delayed(const Duration(milliseconds: 50));
    try {
      final pages = extractPdf(bytes);
      final text = pages.map((p) => p['text'] as String).join(' ').trim();
      if (text.length < 40) {
        // No text layer: this is a scan. Offer to read it with Gemini (up to 20 pages).
        final ok = await aiReady(context, s);
        if (!ok) {
          if (mounted) setState(() => importing = false);
          return;
        }
        if (mounted)
          toast(
            context,
            'This looks like a scan. Reading it with AI (first 20 pages)…',
          );
        final read = await guarded(context, () => Ai(s.cfg).ocrPdf(bytes));
        if (read == null || read.isEmpty) {
          if (mounted && read != null)
            toast(
              context,
              'Could not find readable text in that PDF.',
              error: true,
            );
        } else {
          nb.sources.add(
            Paper(
              id: newId('pdf'),
              title:
                  '${file.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')} (scan)',
              kind: 'pdf',
              abstract: (read.first['text'] as String).substring(
                0,
                (read.first['text'] as String).length < 400
                    ? (read.first['text'] as String).length
                    : 400,
              ),
              passages: read,
            ),
          );
          s.changed();
          if (mounted) toast(context, 'Read ${read.length} scanned pages');
        }
      } else {
        nb.sources.add(
          Paper(
            id: newId('pdf'),
            title: file.name.replaceAll(
              RegExp(r'\.pdf$', caseSensitive: false),
              '',
            ),
            kind: 'pdf',
            abstract: text.substring(0, text.length < 400 ? text.length : 400),
            passages: pages,
          ),
        );
        s.changed();
        toast(context, 'Added ${pages.length} pages');
      }
    } catch (_) {
      toast(context, 'Could not read that PDF.');
    }
    if (mounted) setState(() => importing = false);
  }

  Future<void> _generate(String kind) async {
    if (!await aiReady(context, s)) return;
    setState(() => making = kind);
    final a = await guarded(context, () async {
      final c = Coach(Ai(s.cfg));
      switch (kind) {
        case 'flashcards':
          return c.flashcards(nb);
        case 'quiz':
          return c.quizArtifact(nb);
        case 'feed':
          return c.feed(nb);
        case 'audio':
          return c.audioScript(nb, only: sel);
        case 'mindmap':
          return c.mindmap(nb);
        case 'sim':
          return c.simArtifact(
            nb,
            nb.concept.isNotEmpty ? nb.concept : nb.title,
          );
        default:
          return c.document(kind, nb, only: sel);
      }
    });
    if (a != null) {
      nb.artifacts.insert(0, a);
      s.changed();
      open = a;
      if (a.kind == 'audio') {
        try {
          await _makeAudio(a);
        } catch (e) {
          if (mounted)
            toast(
              context,
              'The script is ready, but the audio could not be made: ${'$e'.replaceFirst('AiException: ', '')}',
              error: true,
            );
        }
      }
    }
    if (mounted) setState(() => making = null);
  }

  /// Turns an audio overview's script into sound and keeps it on this device.
  Future<void> _makeAudio(Artifact a) async {
    final turns = [
      for (final t in (a.data['turns'] as List))
        {'who': '${(t as Map)['who']}', 'text': '${t['text']}'},
    ];
    final wav = await Ai(s.cfg)
        .speak(turns, [for (final h in (a.data['hosts'] as List)) '$h']);
    await AudioStore.put(a.id, wav);
    if (mounted) setState(() {});
  }

  Future<void> _ask() async {
    final text = ask.text.trim();
    if (text.isEmpty || asking) return;
    if (!await aiReady(context, s)) return;
    ask.clear();
    nb.chat.add(Msg('user', text));
    setState(() => asking = true);
    final m = await guarded(
      context,
      () => Coach(Ai(s.cfg)).ask(nb, text, only: sel),
    );
    if (m != null) nb.chat.add(m);
    s.changed();
    if (mounted) setState(() => asking = false);
  }

  @override
  Widget build(BuildContext context) {
    if (open != null) {
      // The back button is pinned above the scrolling content, so a long quiz or the swipeable feed can never push it out of reach.
      // The system back gesture closes the open item first, before it leaves the notebook.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          setState(() => open = null);
        },
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(
                children: [
                  NbBtn(
                    'Back to studio',
                    primary: false,
                    small: true,
                    icon: Icons.arrow_back_rounded,
                    onTap: () => setState(() => open = null),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => setState(() => open = null),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Centered(
                    max: 820,
                    child: artifactBody(
                      open!,
                      onScore: (r, t) => s.log(
                        r >= t * .7 ? 'retest_pass' : 'retest_fail',
                        nb.concept,
                        'Quiz $r/$t',
                      ),
                      onMakeAudio: () => _makeAudio(open!),
                      onReview: (i, knew) =>
                          s.reviewCard('${open!.id}:$i', nb.concept, knew),
                      isDue: (i) => s.srs.isDue('${open!.id}:$i'),
                      onStory: (card) => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StoryScreen(
                            s,
                            StoryContent(
                              StoryKind.flashcard,
                              '${card['front']}',
                              '${card['back']}',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final wide = MediaQuery.sizeOf(context).width > 900;
    final left = _sources();
    final right = _make();
    final label = _gens
        .where((g) => g.$1 == making)
        .map((g) => g.$2)
        .firstOrNull;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Centered(
        max: 1180,
        child: Column(
          children: [
            if (label != null || asking)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: C.slip,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: C.line, width: 1),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: C.ink,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label != null
                            ? 'Making your ${label.toLowerCase()}… this can take 10 to 30 seconds.'
                            : 'Reading your notes and sources…',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: left),
                      const SizedBox(width: 24),
                      Expanded(child: right),
                    ],
                  )
                : Column(children: [left, const SizedBox(height: 24), right]),
          ],
        ),
      ),
    );
  }

  Widget _sources() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Sources', style: serif(30)),
      const SizedBox(height: 4),
      const Text(
        'Everything the AI says here is built only from these and your own notes.',
        style: TextStyle(color: C.mute, height: 1.4),
      ),
      const SizedBox(height: 14),
      NbCard(
        shadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Lb('Find papers'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: NbField(
                    controller: q,
                    hint: 'Search millions of papers',
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 8),
                NbBtn('Search', busy: searching, onTap: _search),
              ],
            ),
            for (final p in results.take(8))
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: NbRow(
                  onTap: () => showPaper(context, p),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              p.meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: C.mute,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      nb.sources.any((x) => x.id == p.id)
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: C.green,
                            )
                          : NbBtn(
                              'Add',
                              small: true,
                              onTap: () => _addSource(p),
                            ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      NbCard(
        shadow: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Lb('Add your own material'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: NbBtn(
                'Upload a PDF, Word, text or Markdown file',
                icon: Icons.upload_file_rounded,
                busy: importing,
                onTap: importing ? null : _pdf,
              ),
            ),
            const SizedBox(height: 14),
            const Lb('Or paste text'),
            const SizedBox(height: 8),
            NbField(controller: pasteT, hint: 'Title'),
            const SizedBox(height: 8),
            NbField(
              controller: pasteB,
              hint: 'Paste an article, lecture notes or an abstract',
              lines: 4,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: NbBtn(
                'Add as source',
                small: true,
                onTap: () {
                  if (pasteB.text.trim().length < 40) {
                    toast(context, 'Paste a little more text');
                    return;
                  }
                  _addSource(
                    Paper(
                      id: newId('tx'),
                      title: pasteT.text.trim().isEmpty
                          ? 'Pasted text'
                          : pasteT.text.trim(),
                      abstract: pasteB.text.trim(),
                      kind: 'note',
                    ),
                  );
                  pasteT.clear();
                  pasteB.clear();
                },
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      if (nb.sources.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text(
            'No sources yet. Upload a file, search for papers or paste text above. You can still make flashcards, a quiz or a mind map from your own notes.',
            style: TextStyle(color: C.mute, height: 1.5),
          ),
        ),
      if (nb.sources.length > 1)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Tick the sources the AI should read. None ticked means all.',
            style: TextStyle(color: C.mute, fontSize: 13),
          ),
        ),
      for (final p in nb.sources)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: NbRow(
            onTap: () => showPaper(context, p),
            child: Row(
              children: [
                Checkbox(
                  value: sel.contains(p.id),
                  activeColor: C.ink,
                  onChanged: (v) => setState(
                    () => v == true ? sel.add(p.id) : sel.remove(p.id),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        p.meta,
                        style: const TextStyle(color: C.mute, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () {
                    nb.sources.remove(p);
                    s.changed();
                    setState(() {});
                  },
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _make() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Make something', style: serif(30)),
      const SizedBox(height: 14),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final g in _gens)
            SizedBox(
              width: 150,
              child: NbBtn(
                making == g.$1 ? 'Working…' : g.$2,
                primary: false,
                icon: g.$3,
                busy: making == g.$1,
                onTap: making == null ? () => _generate(g.$1) : null,
              ),
            ),
        ],
      ),
      const SizedBox(height: 24),
      Text('Ask your sources', style: serif(26)),
      const SizedBox(height: 10),
      if (nb.chat.isEmpty)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Try: "How does what I wrote compare with my sources?" or "Where do my sources disagree?"',
            style: TextStyle(color: C.mute, height: 1.5),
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
      if (asking)
        const Padding(
          padding: EdgeInsets.all(8),
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: C.ink),
          ),
        ),
      Row(
        children: [
          Expanded(
            child: NbField(
              controller: ask,
              hint: 'Ask a question',
              onSubmitted: (_) => _ask(),
            ),
          ),
          const SizedBox(width: 8),
          NbBtn(
            '',
            icon: Icons.arrow_upward_rounded,
            onTap: asking ? null : _ask,
          ),
        ],
      ),
      if (nb.artifacts.isNotEmpty) ...[
        const SizedBox(height: 24),
        Text('Saved', style: serif(26)),
        const SizedBox(height: 10),
        for (final a in nb.artifacts)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NbRow(
              onTap: () => setState(() => open = a),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      a.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(a.kind, style: const TextStyle(color: C.mute)),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () {
                      nb.artifacts.remove(a);
                      AudioStore.remove(a.id);
                      s.changed();
                      setState(() {});
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),
      ],
    ],
  );
}
