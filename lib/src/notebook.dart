import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'canvas_page.dart';
import 'coach.dart';
import 'gate.dart';
import 'models.dart';
import 'page_sheet.dart';
import 'services.dart';
import 'sim.dart';
import 'store.dart';
import 'studio.dart';
import 'theme.dart';

const templates = {'grid': 'Grid', 'ruled': 'Ruled', 'dot': 'Dot', 'blank': 'Blank', 'cornell': 'Cornell', 'typed': 'Typed', 'problems': 'Problems', 'canvas': 'Canvas'};
const penColors = [0xFF0B0B0B, 0xFF1D4ED8, 0xFFB23A24, 0xFF3E8E62, 0xFF7C3AED];

class NotebookScreen extends StatefulWidget {
  const NotebookScreen(this.store, this.nb, {super.key});
  final Store store;
  final Notebook nb;
  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen> {
  Store get s => widget.store;
  Notebook get nb => widget.nb;
  int pageIx = 0, tab = 0;
  String tool = 'pen', selection = '', bubble = '', status = 'Idle';
  int color = penColors[0];
  double width = 3;
  bool coachOpen = false, checking = false;
  Timer? _timer;
  final sheet = GlobalKey<PageSheetState>();
  final coach = GlobalKey<CoachPanelState>();

  NbPage get page => nb.pages[pageIx.clamp(0, nb.pages.length - 1)];
  int get openFlags => nb.pages.fold(0, (a, p) => a + p.flags.where((f) => f.status == 'open').length);

  @override
  void initState() { super.initState(); s.addListener(_r); }
  void _r() { if (mounted) setState(() {}); }
  @override
  void dispose() { s.removeListener(_r); _timer?.cancel(); super.dispose(); }

  DateTime? _lastAuto;

  void _edited() {
    nb.updated = DateTime.now();
    s.changed();
    _timer?.cancel();
    if (!s.agents['Spotter']! || !s.cfg.ready || !s.consent) return;
    _timer = Timer(s.pause, _auto);
  }

  /// Enough new writing since the last check to be worth a request?
  bool _worthChecking(NbPage p) {
    final before = p.lastText.split('\n').toSet();
    final fresh = p.text.split('\n').where((l) => l.trim().isNotEmpty && !before.contains(l)).join().length;
    return fresh >= 15 || p.strokes.length - p.lastStrokes >= 12;
  }

  /// Automatic checks are rationed: a quiet pause, a minimum gap, real new content, a per-page limit and the daily budget.
  void _auto() {
    final p = page;
    if (checking || !s.underCap || p.autoChecks >= Store.maxAutoPerPage || !_worthChecking(p)) return;
    final wait = _lastAuto == null ? Duration.zero : Store.minAutoGap - DateTime.now().difference(_lastAuto!);
    if (wait > Duration.zero) { _timer = Timer(wait, _auto); return; }
    _lastAuto = DateTime.now();
    p.autoChecks++;
    _spot();
  }

  int _hash(NbPage p) => Object.hash(p.text, p.strokes.length, p.strokes.isEmpty ? 0 : p.strokes.last.pts.length);

  Future<void> _spot({bool manual = false}) async {
    final p = page;
    if (checking || (!manual && _hash(p) == p.checkedHash)) return;
    if (p.text.trim().isEmpty && p.strokes.isEmpty) { if (manual) toast(context, 'Write something first'); return; }
    if (manual && !await aiReady(context, s)) return;
    if (!mounted) return;
    setState(() { checking = true; status = 'Checking this page'; });
    try {
      String? img;
      if (p.strokes.isNotEmpty) img = await renderInk(p.strokes);
      final found = await Coach(Ai(s.cfg)).spot(p, nb, imagePng: img);
      p.checkedHash = _hash(p);
      p.lastText = p.text;
      p.lastStrokes = p.strokes.length;
      final known = p.flags.where((f) => f.status != 'open').map((f) => f.quote).toSet();
      p.flags.removeWhere((f) => f.status == 'open');
      var n = 0;
      for (final f in found) {
        if (known.contains(f.quote) && f.quote.isNotEmpty) continue;
        p.flags.add(f); n++;
        s.log('slip', f.concept.isEmpty ? nb.concept : f.concept, f.pattern.isEmpty ? f.message : f.pattern);
      }
      status = n == 0 ? 'Looks fine' : '$n to check';
      if (n > 0 && s.agents['Coach']!) bubble = n == 1 ? 'Something on this page looks off. Take a look?' : '$n things on this page look off.';
      if (n == 0 && manual) toast(context, 'No slips found');
      s.changed();
    } on AiException catch (e) {
      status = 'Idle';
      if (manual && mounted) toast(context, e.message);
    } catch (_) {
      status = 'Idle';
    }
    if (mounted) setState(() => checking = false);
  }

  Future<void> _flag(Flag f) async {
    setState(() => bubble = '');
    final r = await showHints(context, s, nb, page, f);
    if (r == null) return;
    f.status = r;
    if (r == 'fixed') s.log('fixed', f.concept.isEmpty ? nb.concept : f.concept, f.pattern);
    if (r == 'disputed') s.log('disputed', f.concept.isEmpty ? nb.concept : f.concept, f.pattern);
    s.changed();
    setState(() {});
    if (r == 'confirmed' && mounted) { await showRetest(context, s, pattern: f.pattern.isEmpty ? f.message : f.pattern, concept: f.concept.isEmpty ? nb.concept : f.concept); }
  }

  void _addPage(String tpl) {
    nb.pages.add(NbPage(id: newId('pg'), template: tpl));
    setState(() => pageIx = nb.pages.length - 1);
    s.log('page', nb.concept, nb.pages.last.id);
    s.changed();
  }

  void _export() {
    final b = StringBuffer('# ${nb.title}\n');
    if (nb.subject.isNotEmpty) b.writeln('\n_${nb.subject}_');
    for (var i = 0; i < nb.pages.length; i++) {
      final p = nb.pages[i];
      b.writeln('\n## Page ${i + 1}\n');
      b.writeln(p.text.trim().isEmpty ? '(handwriting only)' : p.text.trim());
      for (final f in p.flags) { b.writeln('\n> ${f.status == 'open' ? 'To check' : f.status}: ${f.message}'); }
    }
    for (final a in nb.artifacts) {
      b.writeln('\n---\n');
      if (a.data['text'] is String) { b.writeln(a.data['text']); }
      else if (a.kind == 'flashcards') { b.writeln('# ${a.title}\n'); for (final c in a.data['cards']) { b.writeln('- **${c['front']}**: ${c['back']}'); } }
      else if (a.kind == 'quiz') { b.writeln('# ${a.title}\n'); for (final q in a.data['questions']) { b.writeln('- ${q['q']} (answer: ${q['options'][q['answer']]})'); } }
    }
    if (nb.sources.isNotEmpty) { b.writeln('\n## Sources\n'); for (final x in nb.sources) { b.writeln('- ${x.apa}'); } }
    Clipboard.setData(ClipboardData(text: b.toString()));
    toast(context, 'Notebook copied as Markdown');
  }

  void _picker() => showModalBottomSheet(
        context: context,
        backgroundColor: C.panel,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)), side: BorderSide(color: C.ink, width: 2.5)),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('New page', style: serif(26)),
            const SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [for (final e in templates.entries) NbChip(e.value, onTap: () { Navigator.pop(ctx); _addPage(e.key); })]),
          ]),
        ),
      );

  void _selAction(String a) {
    final t = selection;
    setState(() { coachOpen = true; });
    WidgetsBinding.instance.addPostFrameCallback((_) => coach.currentState?.run(a, t));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final p = page;
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Stack(children: [
          Column(children: [
            _top(narrow),
            Expanded(child: tab == 0 ? _writing(wide, p, narrow) : StudioView(s, nb)),
          ]),
          if (tab == 0 && s.agents['Coach']!)
            Positioned(
              right: 20, bottom: 20, left: coachOpen && !wide ? 12 : null,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (coachOpen)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 400 : double.infinity),
                    child: Padding(padding: const EdgeInsets.only(bottom: 14), child: CoachPanel(key: coach, store: s, nb: nb, page: p, status: status, onClose: () => setState(() => coachOpen = false), onCheck: () => _spot(manual: true), onShowFlag: _flag, onPin: (sim) { p.sims.add(sim); s.changed(); setState(() {}); })),
                  ),
                if (!coachOpen) CoachOrb(count: openFlags, bubble: bubble, onTap: () => setState(() { coachOpen = true; bubble = ''; })),
              ]),
            ),
        ]),
      ),
    );
  }

  String get _statusLine => checking ? 'Coach is checking this page…' : !s.underCap ? 'Daily AI limit reached' : status == 'Idle' ? '' : status;

  Widget _top(bool narrow) => Container(
        padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.ink, width: 2)), color: C.panel),
        child: Row(children: [
          IconButton(tooltip: 'Library', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(nb.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: serif(narrow ? 20 : 24)),
            Row(children: [
              Icon(s.saving ? Icons.sync_rounded : Icons.check_circle_outline_rounded, size: 13, color: C.mute),
              const SizedBox(width: 4),
              Text(s.saving ? 'Saving…' : 'Saved', style: const TextStyle(fontSize: 12, color: C.mute)),
              if (_statusLine.isNotEmpty) Flexible(child: Text('  ·  $_statusLine', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: !s.underCap ? C.bad : C.mute))),
            ]),
          ])),
          if (!narrow) ...[
            PopupMenuButton<String>(
              tooltip: 'Concept',
              onSelected: (v) { nb.concept = v; s.changed(); setState(() {}); },
              itemBuilder: (_) => [for (final c in conceptPath) PopupMenuItem(value: c, child: Text(c))],
              child: Padding(padding: const EdgeInsets.only(right: 8), child: NbChip(nb.concept.isEmpty ? 'Tag concept' : nb.concept, fill: C.slip)),
            ),
            IconButton(tooltip: 'Copy as Markdown', onPressed: _export, icon: const Icon(Icons.ios_share_rounded)),
          ] else PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) { if (v == 'export') { _export(); } else { nb.concept = v; s.changed(); setState(() {}); } },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'export', child: Text('Copy as Markdown')),
              const PopupMenuDivider(),
              for (final c in conceptPath) PopupMenuItem(value: c, child: Text('Concept: $c${nb.concept == c ? '  ✓' : ''}')),
            ],
            icon: const Icon(Icons.more_vert_rounded),
          ),
          Seg<int>(options: const {0: 'Notebook', 1: 'Studio'}, value: tab, onChanged: (v) => setState(() => tab = v)),
        ]),
      );

  Widget _writing(bool wide, NbPage p, bool narrow) {
    return Column(children: [
      _toolbar(narrow),
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), children: [
          for (var i = 0; i < nb.pages.length; i++) Padding(padding: const EdgeInsets.only(right: 8), child: NbChip('Page ${i + 1}${nb.pages[i].flags.any((f) => f.status == 'open') ? ' !' : ''}', on: i == pageIx, onTap: () => setState(() { pageIx = i; selection = ''; }))),
          NbChip('+ New page', onTap: _picker),
        ]),
      ),
      if (selection.trim().isNotEmpty) _selBar(),
      Expanded(
        child: p.isCanvas
            ? CanvasPage(key: ValueKey(p.id), page: p, nb: nb, store: s, onEdit: _edited)
            : SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(wide ? 40 : 12, 8, wide ? 40 : 12, 120),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Column(children: [
                      PageSheet(key: sheet, page: p, tool: tool, color: color, width: width, palm: s.palm, onEdit: _edited, onFlag: _flag, onSelect: (t) { if (t != selection) setState(() => selection = t); }),
                      for (final sim in p.sims) Padding(padding: const EdgeInsets.only(top: 18), child: SimCard(sim, badge: 'Pinned', onChanged: s.changed)),
                    ]),
                  ),
                ),
              ),
      ),
    ]);
  }

  Widget _selBar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
          const Padding(padding: EdgeInsets.only(right: 10), child: Lb('Selected')),
          NbChip('Explain', onTap: () => _selAction('explain')),
          const SizedBox(width: 8),
          if (s.agents['Wonder']!) NbChip('Wonder', onTap: () => _selAction('wonder')),
          const SizedBox(width: 8),
          if (s.agents['Visualizer']!) NbChip('Simulate', onTap: () => _selAction('simulate')),
          const SizedBox(width: 8),
          if (s.agents['Recall']!) NbChip('Quiz me', onTap: () => _selAction('quiz')),
        ])),
      );

  void _moreTools() => showModalBottomSheet(
        context: context,
        backgroundColor: C.panel,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20)), side: BorderSide(color: C.ink, width: 2.5)),
        builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Lb('Ink colour'),
            const SizedBox(height: 10),
            Row(children: [for (final c in penColors) GestureDetector(onTap: () { setState(() => color = c); set(() {}); }, child: Container(width: 36, height: 36, margin: const EdgeInsets.only(right: 12), decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: C.ink, width: color == c ? 4 : 2))))]),
            const SizedBox(height: 16),
            const Lb('Line width'),
            Slider(value: width, min: 1.5, max: 8, onChanged: (v) { setState(() => width = v); set(() {}); }, activeColor: C.ink),
            const SizedBox(height: 8),
            Wrap(spacing: 10, runSpacing: 10, children: [
              NbBtn('Redo', primary: false, small: true, icon: Icons.redo_rounded, onTap: sheet.currentState?.canRedo == true ? () { sheet.currentState!.redo(); Navigator.pop(ctx); setState(() {}); } : null),
              NbBtn('Check this page now', small: true, onTap: () { Navigator.pop(ctx); _spot(manual: true); }),
            ]),
          ]),
        )),
      );

  Widget _toolbar(bool narrow) {
    Widget t(String id, IconData i, String tip) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Tooltip(message: tip, child: GestureDetector(
            onTap: () => setState(() => tool = id),
            child: Container(width: 44, height: 44, decoration: BoxDecoration(color: tool == id ? C.accent : C.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.ink, width: 2)), child: Icon(i, size: 22, color: C.ink)),
          )),
        );
    final st = sheet.currentState;
    final tools = [t('pen', Icons.edit_rounded, 'Pen'), t('marker', Icons.brush_rounded, 'Highlighter'), t('eraser', Icons.cleaning_services_rounded, 'Eraser'), t('text', Icons.text_fields_rounded, 'Type')];
    final undo = IconButton(tooltip: 'Undo', onPressed: st?.canUndo == true ? () { st!.undo(); setState(() {}); } : null, icon: const Icon(Icons.undo_rounded));
    if (narrow) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 2),
        child: Row(children: [...tools, undo, IconButton(tooltip: 'More tools', onPressed: _moreTools, icon: const Icon(Icons.tune_rounded))]),
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(children: [
        ...tools,
        const SizedBox(width: 8),
        for (final c in penColors)
          GestureDetector(onTap: () => setState(() => color = c), child: Container(width: 28, height: 28, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: C.ink, width: color == c ? 4 : 2)))),
        SizedBox(width: 110, child: Slider(value: width, min: 1.5, max: 8, onChanged: (v) => setState(() => width = v), activeColor: C.ink)),
        undo,
        IconButton(tooltip: 'Redo', onPressed: st?.canRedo == true ? () { st!.redo(); setState(() {}); } : null, icon: const Icon(Icons.redo_rounded)),
        NbBtn(checking ? 'Checking' : 'Check page', small: true, primary: false, busy: checking, onTap: () => _spot(manual: true)),
      ]),
    );
  }
}
