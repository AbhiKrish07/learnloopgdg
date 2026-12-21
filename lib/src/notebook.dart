import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio.dart';
import 'canvas_page.dart';
import 'cloud.dart';
import 'share.dart';
import 'coach.dart';
import 'gate.dart';
import 'models.dart';
import 'page_sheet.dart';
import 'pdf_export.dart';
import 'pdf_import.dart';
import 'services.dart';
import 'sim.dart';
import 'store.dart';
import 'studio.dart';
import 'theme.dart';

const templates = {
  'grid': 'Grid',
  'ruled': 'Ruled',
  'dot': 'Dot',
  'blank': 'Blank',
  'cornell': 'Cornell',
  'typed': 'Typed',
  'problems': 'Problems',
  'canvas': 'Canvas',
};
const _paperTemplates = {
  'grid': 'Grid',
  'ruled': 'Ruled',
  'dot': 'Dot',
  'blank': 'Blank',
  'cornell': 'Cornell',
  'problems': 'Problems',
};
const _paperNames = {'white': 'White', 'cream': 'Cream', 'gray': 'Gray'};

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
  String tool = 'pen',
      penType = 'pen',
      eraserMode = 'stroke',
      shape = 'line',
      selection = '',
      bubble = '',
      status = 'Idle';
  bool snap = true, lock = false, ruler = false;
  double zoom = 1;
  int color = penColors[0];
  double width = 3;
  bool coachOpen = false, checking = false;
  Timer? _timer;
  final sheet = GlobalKey<PageSheetState>();
  final coach = GlobalKey<CoachPanelState>();

  NbPage get page => nb.pages[pageIx.clamp(0, nb.pages.length - 1)];
  int get openFlags => nb.pages.fold(
    0,
    (a, p) => a + p.flags.where((f) => f.status == 'open').length,
  );

  @override
  void initState() {
    super.initState();
    s.addListener(_r);
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_r);
    _timer?.cancel();
    super.dispose();
  }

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
    final fresh = p.text
        .split('\n')
        .where((l) => l.trim().isNotEmpty && !before.contains(l))
        .join()
        .length;
    return fresh >= 15 || p.strokes.length - p.lastStrokes >= 12;
  }

  /// Automatic checks are rationed: a quiet pause, a minimum gap, real new content, a per-page limit and the daily budget.
  void _auto() {
    final p = page;
    if (checking ||
        !s.underCap ||
        p.autoChecks >= Store.maxAutoPerPage ||
        !_worthChecking(p))
      return;
    final wait = _lastAuto == null
        ? Duration.zero
        : Store.minAutoGap - DateTime.now().difference(_lastAuto!);
    if (wait > Duration.zero) {
      _timer = Timer(wait, _auto);
      return;
    }
    _lastAuto = DateTime.now();
    p.autoChecks++;
    _spot();
  }

  int _hash(NbPage p) => Object.hash(
    p.text,
    p.strokes.length,
    p.strokes.isEmpty ? 0 : p.strokes.last.pts.length,
  );

  Future<void> _spot({bool manual = false}) async {
    final p = page;
    if (checking || (!manual && _hash(p) == p.checkedHash)) return;
    if (p.text.trim().isEmpty && p.strokes.isEmpty) {
      if (manual) toast(context, 'Write something first');
      return;
    }
    if (manual && !await aiReady(context, s)) return;
    if (!mounted) return;
    setState(() {
      checking = true;
      status = 'Checking this page';
    });
    try {
      String? img;
      if (p.strokes.isNotEmpty) img = await renderInk(p.strokes);
      final found = await Coach(Ai(s.cfg))
          .spot(p, nb, imagePng: img, profile: s.learnerProfile(nb.concept));
      p.checkedHash = _hash(p);
      p.lastText = p.text;
      p.lastStrokes = p.strokes.length;
      final known = p.flags
          .where((f) => f.status != 'open')
          .map((f) => f.quote)
          .toSet();
      p.flags.removeWhere((f) => f.status == 'open');
      var n = 0;
      for (final f in found) {
        if (known.contains(f.quote) && f.quote.isNotEmpty) continue;
        p.flags.add(f);
        n++;
        s.log(
          'slip',
          f.concept.isEmpty ? nb.concept : f.concept,
          f.pattern.isEmpty ? f.message : f.pattern,
        );
      }
      status = n == 0 ? 'Looks fine' : '$n to check';
      if (n > 0 && s.agents['Coach']!)
        bubble = n == 1
            ? 'Something on this page looks off. Take a look?'
            : '$n things on this page look off.';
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
    if (r == 'fixed')
      s.log('fixed', f.concept.isEmpty ? nb.concept : f.concept, f.pattern);
    if (r == 'disputed')
      s.log('disputed', f.concept.isEmpty ? nb.concept : f.concept, f.pattern);
    s.changed();
    setState(() {});
    if (r == 'confirmed' && mounted) {
      await showRetest(
        context,
        s,
        pattern: f.pattern.isEmpty ? f.message : f.pattern,
        concept: f.concept.isEmpty ? nb.concept : f.concept,
      );
    }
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
      b.writeln(p.allText.isEmpty ? '(handwriting only)' : p.allText);
      for (final f in p.flags) {
        b.writeln(
          '\n> ${f.status == 'open' ? 'To check' : f.status}: ${f.message}',
        );
      }
    }
    for (final a in nb.artifacts) {
      b.writeln('\n---\n');
      if (a.data['text'] is String) {
        b.writeln(a.data['text']);
      } else if (a.kind == 'flashcards') {
        b.writeln('# ${a.title}\n');
        for (final c in a.data['cards']) {
          b.writeln('- **${c['front']}**: ${c['back']}');
        }
      } else if (a.kind == 'quiz') {
        b.writeln('# ${a.title}\n');
        for (final q in a.data['questions']) {
          b.writeln('- ${q['q']} (answer: ${q['options'][q['answer']]})');
        }
      }
    }
    if (nb.sources.isNotEmpty) {
      b.writeln('\n## Sources\n');
      for (final x in nb.sources) {
        b.writeln('- ${x.apa}');
      }
    }
    Clipboard.setData(ClipboardData(text: b.toString()));
    toast(context, 'Notebook copied as Markdown');
  }

  void _picker() => showModalBottomSheet(
    context: context,
    backgroundColor: C.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      side: const BorderSide(color: C.line, width: 1),
    ),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New page', style: serif(26)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final e in templates.entries)
                NbChip(
                  e.value,
                  onTap: () {
                    Navigator.pop(ctx);
                    _addPage(e.key);
                  },
                ),
            ],
          ),
        ],
      ),
    ),
  );

  void _selAction(String a) {
    final t = selection;
    setState(() {
      coachOpen = true;
    });
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => coach.currentState?.run(a, t),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final p = page;
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _top(narrow),
                Expanded(
                  child: tab == 0
                      ? _writing(wide, p, narrow)
                      : StudioView(s, nb),
                ),
              ],
            ),
            if (tab == 0 && s.agents['Coach']!)
              Positioned(
                right: 20,
                bottom: 20,
                left: coachOpen && !wide ? 12 : null,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (coachOpen)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide ? 400 : double.infinity,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: CoachPanel(
                            key: coach,
                            store: s,
                            nb: nb,
                            page: p,
                            status: status,
                            onClose: () => setState(() => coachOpen = false),
                            onCheck: () => _spot(manual: true),
                            onShowFlag: _flag,
                            onPin: (sim) {
                              p.sims.add(sim);
                              s.changed();
                              setState(() {});
                            },
                          ),
                        ),
                      ),
                    if (!coachOpen)
                      CoachOrb(
                        count: openFlags,
                        bubble: bubble,
                        onTap: () => setState(() {
                          coachOpen = true;
                          bubble = '';
                        }),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  String get _statusLine => checking
      ? 'Coach is checking this page…'
      : !s.underCap
      ? 'Daily AI limit reached'
      : status == 'Idle'
      ? ''
      : status;

  static const navy = Color(0xFF1C2B4A);
  static const navyMute = Color(0xFFB9C3D9);

  Widget _top(bool narrow) => Container(
    padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
    color: navy,
    child: Theme(
      data: Theme.of(context).copyWith(
        iconTheme: const IconThemeData(color: Colors.white),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: Colors.white),
        ),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 6),
            child: IconButton(
              style: IconButton.styleFrom(
                backgroundColor: const Color(0x22FFFFFF),
              ),
              tooltip: 'Library',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nb.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: serif(narrow ? 20 : 24, color: Colors.white),
                ),
                Row(
                  children: [
                    Icon(
                      s.saving
                          ? Icons.sync_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 13,
                      color: navyMute,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      s.saving ? 'Saving…' : 'Saved',
                      style: const TextStyle(fontSize: 12, color: navyMute),
                    ),
                    if (_statusLine.isNotEmpty)
                      Flexible(
                        child: Text(
                          '  ·  $_statusLine',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: !s.underCap
                                ? const Color(0xFFFF9C8A)
                                : navyMute,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (!narrow) ...[
            PopupMenuButton<String>(
              tooltip: 'Concept',
              onSelected: (v) {
                nb.concept = v;
                s.changed();
                setState(() {});
              },
              itemBuilder: (_) => [
                for (final c in conceptPath)
                  PopupMenuItem(value: c, child: Text(c)),
              ],
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: NbChip(
                  nb.concept.isEmpty ? 'Tag concept' : nb.concept,
                  fill: C.slip,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Copy as Markdown',
              onPressed: _export,
              icon: const Icon(Icons.ios_share_rounded),
            ),
          ] else
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                if (v == 'export') {
                  _export();
                } else {
                  nb.concept = v;
                  s.changed();
                  setState(() {});
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'export',
                  child: Text('Copy as Markdown'),
                ),
                const PopupMenuDivider(),
                for (final c in conceptPath)
                  PopupMenuItem(
                    value: c,
                    child: Text('Concept: $c${nb.concept == c ? '  ✓' : ''}'),
                  ),
              ],
              icon: const Icon(Icons.more_vert_rounded),
            ),
          Seg<int>(
            options: const {0: 'Notebook', 1: 'Studio'},
            value: tab,
            onChanged: (v) => setState(() => tab = v),
          ),
        ],
      ),
    ),
  );

  Widget _writing(bool wide, NbPage p, bool narrow) {
    return Column(
      children: [
        _toolbar(narrow),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            children: [
              for (var i = 0; i < nb.pages.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: NbChip(
                    'Page ${i + 1}${nb.pages[i].flags.any((f) => f.status == 'open') ? ' !' : ''}',
                    on: i == pageIx,
                    onTap: () => setState(() {
                      pageIx = i;
                      selection = '';
                    }),
                  ),
                ),
              NbChip('+ New page', onTap: _picker),
            ],
          ),
        ),
        if (selection.trim().isNotEmpty) _selBar(),
        Expanded(
          child: p.isCanvas
              ? CanvasPage(
                  key: ValueKey(p.id),
                  page: p,
                  nb: nb,
                  store: s,
                  onEdit: _edited,
                )
              : LayoutBuilder(
                  builder: (ctx, box) {
                    final pad = wide ? 40.0 : 12.0;
                    final base = math.min(820.0, box.maxWidth - pad * 2);
                    final pw = base * zoom;
                    final noScroll = lock
                        ? const NeverScrollableScrollPhysics()
                        : null;
                    final vertical = SingleChildScrollView(
                      physics: noScroll,
                      padding: EdgeInsets.fromLTRB(pad, 8, pad, 120),
                      child: Center(
                        child: SizedBox(
                          width: pw,
                          child: Column(
                            children: [
                              PageSheet(
                                key: sheet,
                                page: p,
                                tool: tool,
                                penType: penType,
                                eraserMode: eraserMode,
                                shape: shape,
                                snap: snap,
                                ruler: ruler,
                                zoom: zoom,
                                color: color,
                                width: width,
                                palm: s.palm,
                                onEdit: _edited,
                                onFlag: _flag,
                                onSelect: (t) {
                                  if (t != selection)
                                    setState(() => selection = t);
                                },
                                onZoom: (z) => setState(() => zoom = z),
                                onDrawing: (d) {
                                  if (d != lock) setState(() => lock = d);
                                },
                              ),
                              for (final sim in p.sims)
                                Padding(
                                  padding: const EdgeInsets.only(top: 18),
                                  child: SimCard(
                                    sim,
                                    badge: 'Pinned',
                                    onChanged: s.changed,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                    if (pw + pad * 2 <= box.maxWidth) return vertical;
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: noScroll,
                      child: SizedBox(
                        width: pw + pad * 2,
                        height: box.maxHeight,
                        child: vertical,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _selBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: Lb('Selected'),
          ),
          NbChip('Explain', onTap: () => _selAction('explain')),
          const SizedBox(width: 8),
          if (s.agents['Wonder']!)
            NbChip('Wonder', onTap: () => _selAction('wonder')),
          const SizedBox(width: 8),
          if (s.agents['Visualizer']!)
            NbChip('Simulate', onTap: () => _selAction('simulate')),
          const SizedBox(width: 8),
          if (s.agents['Recall']!)
            NbChip('Quiz me', onTap: () => _selAction('quiz')),
        ],
      ),
    ),
  );

  // ───────────────────────── tools ─────────────────────────

  static const _toolIcons = {
    'pen': (Icons.edit_rounded, 'Pen'),
    'marker': (Icons.brush_rounded, 'Highlighter'),
    'eraser': (Icons.cleaning_services_rounded, 'Eraser'),
    'lasso': (Icons.highlight_alt_rounded, 'Select'),
    'shape': (Icons.category_outlined, 'Shapes'),
    'text': (Icons.text_fields_rounded, 'Type'),
    'box': (Icons.text_snippet_outlined, 'Text box'),
    'hand': (Icons.pan_tool_alt_outlined, 'Move page'),
    'laser': (Icons.adjust_rounded, 'Laser pointer'),
  };

  void _pickTool(String id) {
    if (tool == id &&
        const {'pen', 'marker', 'eraser', 'lasso', 'shape'}.contains(id)) {
      _toolOptions(id);
      return;
    }
    setState(() => tool = id);
  }

  Widget _swatches(void Function(void Function()) set) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final c in penColors)
        GestureDetector(
          onTap: () {
            setState(() => color = c);
            set(() {});
          },
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Color(c),
              shape: BoxShape.circle,
              border: Border.all(
                color: color == c ? C.blue : C.line,
                width: color == c ? 3 : 1,
              ),
            ),
          ),
        ),
    ],
  );

  void _toolOptions(String id) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      side: const BorderSide(color: C.line, width: 1),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        Widget chips<T>(Map<T, String> m, T cur, void Function(T) pick) => Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final e in m.entries)
              NbChip(
                e.value,
                on: cur == e.key,
                onTap: () {
                  pick(e.key);
                  set(() {});
                },
              ),
          ],
        );
        final colourAndWidth = [
          const SizedBox(height: 16),
          const Lb('Colour'),
          const SizedBox(height: 10),
          _swatches(set),
          const SizedBox(height: 16),
          const Lb('Thickness'),
          Slider(
            value: width,
            min: 1.5,
            max: 10,
            onChanged: (v) {
              setState(() => width = v);
              set(() {});
            },
            activeColor: C.ink,
          ),
        ];
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_toolIcons[id]!.$2, style: serif(26)),
                const SizedBox(height: 12),
                if (id == 'pen') ...[
                  const Lb('Pen'),
                  const SizedBox(height: 8),
                  chips(penTypes, penType, (v) => setState(() => penType = v)),
                  ...colourAndWidth,
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hold to make a clean shape'),
                    subtitle: const Text(
                      'Pause at the end of a stroke to straighten a line or tidy a circle or rectangle.',
                    ),
                    value: snap,
                    onChanged: (v) {
                      setState(() => snap = v);
                      set(() {});
                    },
                  ),
                ],
                if (id == 'marker') ...colourAndWidth,
                if (id == 'shape') ...[
                  const Lb('Shape'),
                  const SizedBox(height: 8),
                  chips(shapeTypes, shape, (v) => setState(() => shape = v)),
                  ...colourAndWidth,
                ],
                if (id == 'eraser') ...[
                  const Lb('Eraser'),
                  const SizedBox(height: 8),
                  chips(
                    const {
                      'stroke': 'Whole stroke',
                      'pixel': 'Part of a stroke',
                    },
                    eraserMode,
                    (v) => setState(() => eraserMode = v),
                  ),
                  const SizedBox(height: 16),
                  NbBtn(
                    'Clear this page\'s ink',
                    primary: false,
                    small: true,
                    onTap: () {
                      Navigator.pop(ctx);
                      _clearInk();
                    },
                  ),
                ],
                if (id == 'lasso') ...[
                  const Text(
                    'Draw a loop around ink or pictures to select them. Then drag to move, pull the corner dot to resize, or use the bar to copy, cut, duplicate, recolour or delete.',
                    style: TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  NbBtn(
                    'Paste',
                    small: true,
                    primary: false,
                    onTap: sheet.currentState?.canPaste == true
                        ? () {
                            Navigator.pop(ctx);
                            sheet.currentState!.paste();
                          }
                        : null,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );

  void _clearInk() {
    final st = sheet.currentState;
    if (st == null || page.strokes.isEmpty) return;
    st.selectAllForDelete();
  }

  void _zoomBy(double f) =>
      setState(() => zoom = (zoom * f).clamp(.6, 3.0).toDouble());

  Widget _toolbar(bool narrow) {
    final st = sheet.currentState;
    Widget t(String id) {
      final (icon, tip) = _toolIcons[id]!;
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Tooltip(
          message: tool == id ? '$tip (tap again for options)' : tip,
          child: Semantics(
            button: true,
            selected: tool == id,
            label: tip,
            child: GestureDetector(
              onTap: () => _pickTool(id),
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tool == id ? C.accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 22, color: tool == id ? C.ink : C.bg),
              ),
            ),
          ),
        ),
      );
    }

    Widget ic(IconData i, String tip, VoidCallback? f) => IconButton(
      tooltip: tip,
      onPressed: f,
      icon: Icon(i),
      visualDensity: VisualDensity.compact,
    );
    // Wraps onto a second line when the screen is narrow, so every button stays reachable without sideways scrolling.
    return Padding(
      padding: EdgeInsets.fromLTRB(narrow ? 10 : 16, 6, narrow ? 10 : 16, 2),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: C.ink,
          borderRadius: BorderRadius.circular(30),
          boxShadow: softShadow,
        ),
        child: Theme(
          data: Theme.of(context).copyWith(
            iconTheme: const IconThemeData(color: C.bg),
            iconButtonTheme: IconButtonThemeData(
              style: IconButton.styleFrom(
                foregroundColor: C.bg,
                disabledForegroundColor: const Color(0x55F6F0D9),
              ),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: C.bg),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              children: [
                for (final id in _toolIcons.keys) t(id),
                Container(
                  width: 2,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: C.bg.withValues(alpha: .25),
                ),
                // Quick colour dots for the drawing tools.
                if (const {'pen', 'marker', 'shape'}.contains(tool))
                  for (final c in penColors.take(5))
                    GestureDetector(
                      onTap: () => setState(() => color = c),
                      child: Container(
                        width: 26,
                        height: 26,
                        margin: const EdgeInsets.only(right: 7),
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == c
                                ? C.accent
                                : const Color(0x55F6F0D9),
                            width: color == c ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ic(
                      Icons.undo_rounded,
                      'Undo',
                      st?.canUndo == true
                          ? () {
                              st!.undo();
                              setState(() {});
                            }
                          : null,
                    ),
                    ic(
                      Icons.redo_rounded,
                      'Redo',
                      st?.canRedo == true
                          ? () {
                              st!.redo();
                              setState(() {});
                            }
                          : null,
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ic(
                      Icons.remove_rounded,
                      'Zoom out',
                      () => _zoomBy(1 / 1.2),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => zoom = 1),
                      child: SizedBox(
                        width: 44,
                        child: Text(
                          '${(zoom * 100).round()}%',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    ic(Icons.add_rounded, 'Zoom in', () => _zoomBy(1.2)),
                  ],
                ),
                ic(
                  Icons.straighten_rounded,
                  ruler ? 'Ruler on: pen draws straight lines' : 'Ruler',
                  () {
                    setState(() => ruler = !ruler);
                    toast(
                      context,
                      ruler
                          ? 'Ruler on: the pen and highlighter draw straight lines at neat angles.'
                          : 'Ruler off',
                    );
                  },
                ),
                ic(Icons.emoji_emotions_outlined, 'Stickers', _stickers),
                ic(
                  Icons.add_photo_alternate_outlined,
                  'Add picture',
                  _addPicture,
                ),
                ic(Icons.view_carousel_outlined, 'Pages', _pagesSheet),
                ic(Icons.search_rounded, 'Search this notebook', _searchSheet),
                const SizedBox(width: 6),
                NbBtn(
                  checking ? 'Checking' : 'Check page',
                  small: true,
                  primary: false,
                  busy: checking,
                  onTap: () => _spot(manual: true),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: (v) {
                    switch (v) {
                      case 'ocr':
                        _transcribe();
                      case 'share':
                        _share();
                      case 'record':
                        _recordings();
                      case 'annotate':
                        _annotatePdf();
                      case 'pdf':
                        _exportPdf();
                      case 'md':
                        _export();
                      case 'paper':
                        _paperSheet();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'paper',
                      child: Text('Paper and template'),
                    ),
                    PopupMenuItem(
                      value: 'ocr',
                      child: Text('Handwriting to text'),
                    ),
                    PopupMenuItem(
                      value: 'share',
                      child: Text('Share (read-only copy)'),
                    ),
                    PopupMenuItem(
                      value: 'record',
                      child: Text('Voice recordings'),
                    ),
                    PopupMenuItem(
                      value: 'annotate',
                      child: Text('Annotate a PDF'),
                    ),
                    PopupMenuItem(value: 'pdf', child: Text('Export as PDF')),
                    PopupMenuItem(value: 'md', child: Text('Copy as Markdown')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── pictures, paper, pages ─────────────────────────

  static const _stickerSet = [
    '⭐',
    '✅',
    '❌',
    '❓',
    '❗',
    '💡',
    '📌',
    '⚠️',
    '❤️',
    '🎯',
    '🔥',
    '👍',
    '📖',
    '✏️',
    '🧠',
    '⏰',
  ];

  void _stickers() => showModalBottomSheet(
    context: context,
    backgroundColor: C.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      side: const BorderSide(color: C.line, width: 1),
    ),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Stickers', style: serif(26)),
          const SizedBox(height: 4),
          const Text(
            'Tap one to put it on the page, then drag it where you want it.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final e in _stickerSet)
                GestureDetector(
                  onTap: () async {
                    Navigator.pop(ctx);
                    if (page.isCanvas) {
                      toast(
                        context,
                        'Stickers go on writing pages, not canvas pages.',
                      );
                      return;
                    }
                    setState(() => tool = 'box');
                    await Future.delayed(const Duration(milliseconds: 50));
                    sheet.currentState?.addSticker(e);
                  },
                  child: Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: C.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: C.line, width: 1),
                    ),
                    child: Text(e, style: const TextStyle(fontSize: 28)),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _share() async {
    if (!CloudShare.signedIn) {
      toast(
        context,
        'Sign in with an account to share. Guest mode is offline only.',
      );
      return;
    }
    final rules = await showDialog<({Duration? expires, bool comments})>(
      context: context,
      builder: (c) {
        Duration? exp;
        var com = false;
        return StatefulBuilder(
          builder: (c, set) => AlertDialog(
            title: Text('Share this notebook', style: serif(24)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Link stays valid for:'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final o in <(String, Duration?)>[
                      ('Until I stop it', null),
                      ('1 day', const Duration(days: 1)),
                      ('7 days', const Duration(days: 7)),
                      ('30 days', const Duration(days: 30)),
                    ])
                      ChoiceChip(
                        label: Text(o.$1),
                        selected: exp == o.$2,
                        onSelected: (_) => set(() => exp = o.$2),
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Let viewers leave comments'),
                  value: com,
                  onChanged: (v) => set(() => com = v),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(c, (expires: exp, comments: com)),
                child: const Text('Share'),
              ),
            ],
          ),
        );
      },
    );
    if (rules == null) return;
    String code;
    List<Map<String, dynamic>> notes = [];
    try {
      code = await CloudShare.publish(
        nb,
        shareData(nb),
        expiresIn: rules.expires,
        allowComments: rules.comments,
      );
      if (rules.comments) {
        try {
          notes = await CloudShare.comments(code);
        } catch (_) {}
      }
    } catch (e) {
      if (mounted)
        toast(
          context,
          e is String
              ? e
              : 'Could not share. Check your connection and try again.',
          error: true,
        );
      return;
    }
    nb.shareId = code;
    s.changed();
    if (!mounted) return;
    final stop = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Share code', style: serif(24)),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Anyone with this code can open their own read-only copy of this notebook as it is now${rules.expires == null ? '' : ' until it expires'}. Voice recordings are not included. Share again to update the copy; stop sharing to turn the code off.',
                style: TextStyle(height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: C.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: C.line, width: 1),
                ),
                child: SelectableText(
                  code,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (rules.comments) ...[
                const SizedBox(height: 14),
                Text(
                  notes.isEmpty
                      ? 'No comments yet.'
                      : 'Comments (${notes.length})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final n in notes.take(20))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${(n['author'] as String).isEmpty ? 'Someone' : n['author']}: ${n['body']}',
                    ),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Stop sharing'),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              toast(c, 'Code copied');
            },
            child: const Text('Copy code'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (stop == true) {
      try {
        await CloudShare.unshare(code);
        nb.shareId = '';
        s.changed();
        if (mounted)
          toast(context, 'Sharing stopped. The code no longer works.');
      } catch (_) {
        if (mounted)
          toast(context, 'Could not stop sharing. Try again.', error: true);
      }
    }
  }

  void _recordings() => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      side: const BorderSide(color: C.line, width: 1),
    ),
    builder: (ctx) => _RecordingsSheet(
      nb: nb,
      onChanged: () {
        s.changed();
        if (mounted) setState(() {});
      },
    ),
  );

  Future<void> _annotatePdf() async {
    final f = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    final file = f?.single;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    final total = pdfPageCount(bytes);
    toast(
      context,
      total > maxPdfPages
          ? 'Importing the first $maxPdfPages of $total pages…'
          : 'Importing $total pages…',
    );
    try {
      final pages = await pdfToPages(bytes);
      if (pages.isEmpty) throw Exception('empty');
      final blank =
          nb.pages.length == 1 &&
          page.allText.isEmpty &&
          page.strokes.isEmpty &&
          page.images.isEmpty;
      if (blank) nb.pages.clear();
      final first = nb.pages.length;
      nb.pages.addAll(pages);
      setState(() {
        pageIx = first;
        tool = 'pen';
      });
      s.log('page', nb.concept, pages.first.id);
      s.changed();
      if (mounted)
        toast(
          context,
          'Added ${pages.length} PDF pages. Write, highlight or add text boxes on them.',
        );
    } catch (_) {
      if (mounted) toast(context, 'Could not open that PDF.', error: true);
    }
  }

  Future<void> _addPicture() async {
    final f = await FilePicker.pickFiles(type: FileType.image);
    final file = f?.single;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 1200 * 1024) {
      if (mounted)
        toast(
          context,
          'Pictures can be up to 1.2 MB so notebooks stay fast. Try a smaller or compressed one.',
          error: true,
        );
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final fr = await codec.getNextFrame();
      final w = fr.image.width.toDouble(), h = fr.image.height.toDouble();
      final k = math.min(400 / w, 400 / h).clamp(0.05, 1.0);
      if (page.isCanvas) {
        if (mounted)
          toast(context, 'Pictures go on writing pages, not canvas pages.');
        return;
      }
      final im = PageImage(
        id: newId('im'),
        b64: base64Encode(bytes),
        x: 120,
        y: 160,
        w: w * k,
        h: h * k,
      );
      setState(() => tool = 'lasso');
      await Future.delayed(const Duration(milliseconds: 50));
      sheet.currentState?.addImage(im);
    } catch (_) {
      if (mounted) toast(context, 'Could not read that picture.', error: true);
    }
  }

  void _paperSheet() => showModalBottomSheet(
    context: context,
    backgroundColor: C.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      side: const BorderSide(color: C.line, width: 1),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Paper', style: serif(26)),
            const SizedBox(height: 14),
            const Lb('Colour'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: [
                for (final e in _paperNames.entries)
                  NbChip(
                    e.value,
                    on: page.paper == e.key,
                    onTap: () {
                      page.paper = e.key;
                      s.changed();
                      set(() {});
                      setState(() {});
                    },
                  ),
              ],
            ),
            if (!page.isTyped && !page.isCanvas) ...[
              const SizedBox(height: 16),
              const Lb('Template'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final e in _paperTemplates.entries)
                    NbChip(
                      e.value,
                      on: page.template == e.key,
                      onTap: () {
                        page.template = e.key;
                        s.changed();
                        set(() {});
                        setState(() {});
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );

  NbPage _copyPage(NbPage p) {
    final j = jsonDecode(jsonEncode(p.toJson())) as Map;
    j['id'] = newId('pg');
    return NbPage.fromJson(j)..flags.clear();
  }

  void _pagesSheet() => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      side: const BorderSide(color: C.line, width: 1),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        void edit(VoidCallback f) {
          f();
          nb.updated = DateTime.now();
          s.changed();
          set(() {});
          setState(() {
            pageIx = pageIx.clamp(0, nb.pages.length - 1);
          });
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * .8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 6),
                  child: Row(
                    children: [
                      Expanded(child: Text('Pages', style: serif(26))),
                      NbBtn(
                        'Add page',
                        small: true,
                        onTap: () {
                          Navigator.pop(ctx);
                          _picker();
                        },
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ReorderableListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    buildDefaultDragHandles: false,
                    itemCount: nb.pages.length,
                    onReorderItem: (o, n) => edit(() {
                      final cur = page;
                      nb.pages.insert(n, nb.pages.removeAt(o));
                      pageIx = nb.pages.indexOf(cur);
                    }),
                    itemBuilder: (_, i) {
                      final p = nb.pages[i];
                      final label = p.allText.isEmpty
                          ? (p.images.any((m) => m.locked)
                                ? 'PDF page'
                                : p.strokes.isEmpty
                                ? 'Empty'
                                : 'Handwriting')
                          : p.allText.split('\n').first;
                      return Container(
                        key: ValueKey(p.id),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: i == pageIx
                              ? C.accent.withValues(alpha: .25)
                              : C.bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: C.line, width: 1),
                        ),
                        child: ListTile(
                          onTap: () {
                            setState(() => pageIx = i);
                            Navigator.pop(ctx);
                          },
                          leading: SizedBox(width: 52, child: PageThumb(p)),
                          title: Text(
                            'Page ${i + 1}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${templates[p.template] ?? p.template} · $label',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PopupMenuButton<String>(
                                tooltip: 'Page actions',
                                onSelected: (v) {
                                  switch (v) {
                                    case 'dup':
                                      edit(() {
                                        nb.pages.insert(i + 1, _copyPage(p));
                                      });
                                    case 'clear':
                                      edit(() {
                                        p.strokes.clear();
                                        p.images.clear();
                                        p.boxes.clear();
                                        p.text = '';
                                        p.flags.clear();
                                      });
                                    case 'del':
                                      edit(() {
                                        if (nb.pages.length > 1)
                                          nb.pages.removeAt(i);
                                      });
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'dup',
                                    child: Text('Duplicate'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'clear',
                                    child: Text('Clear page'),
                                  ),
                                  if (nb.pages.length > 1)
                                    const PopupMenuItem(
                                      value: 'del',
                                      child: Text('Delete page'),
                                    ),
                                ],
                              ),
                              ReorderableDragStartListener(
                                index: i,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  void _searchSheet() {
    final q = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        side: const BorderSide(color: C.line, width: 1),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final term = q.text.trim().toLowerCase();
          final hits = <(int, String)>[];
          if (term.isNotEmpty) {
            for (var i = 0; i < nb.pages.length; i++) {
              final src =
                  '${nb.pages[i].allText}\n${nb.pages[i].ocr}\n${nb.pages[i].nodes.map((n) => '${n.title} ${n.body}').join('\n')}';
              final at = src.toLowerCase().indexOf(term);
              if (at >= 0)
                hits.add((
                  i,
                  src
                      .substring(
                        math.max(0, at - 30),
                        math.min(src.length, at + term.length + 50),
                      )
                      .replaceAll('\n', ' '),
                ));
            }
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              22,
              24,
              MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Search this notebook', style: serif(26)),
                const SizedBox(height: 12),
                NbField(
                  controller: q,
                  hint: 'Typed text and converted handwriting',
                  onChanged: (_) => set(() {}),
                ),
                const SizedBox(height: 12),
                if (term.isEmpty)
                  const Text(
                    'Handwriting is searchable after you run "Handwriting to text" on that page.',
                    style: TextStyle(color: C.mute, height: 1.4),
                  ),
                if (term.isNotEmpty && hits.isEmpty)
                  const Text('No matches.', style: TextStyle(color: C.mute)),
                for (final h in hits)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Page ${h.$1 + 1}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text('…${h.$2}…', maxLines: 2),
                    onTap: () {
                      setState(() => pageIx = h.$1);
                      Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ───────────────────────── handwriting to text, PDF ─────────────────────────

  Future<void> _transcribe() async {
    final p = page;
    if (p.strokes.isEmpty) {
      toast(context, 'There is no handwriting on this page.');
      return;
    }
    if (!await aiReady(context, s)) return;
    if (!mounted) return;
    toast(context, 'Reading your handwriting…');
    final text = await guarded(
      context,
      () async => Coach(Ai(s.cfg)).transcribe(await renderInk(p.strokes)),
    );
    if (text == null || !mounted) return;
    if (text.isEmpty) {
      toast(
        context,
        'Could not read any handwriting on this page.',
        error: true,
      );
      return;
    }
    p.ocr = text;
    s.changed();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your handwriting as text'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: SelectableText(text, style: const TextStyle(height: 1.5)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(ctx);
              toast(context, 'Copied');
            },
            child: const Text('Copy'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _addPage('typed');
              page.text = text;
              s.changed();
              setState(() {});
            },
            child: const Text('Add as typed page'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportPdf() async {
    try {
      final bytes = exportPdf(nb);
      final name =
          '${nb.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_')}.pdf';
      await FilePicker.saveFile(
        fileName: name.isEmpty ? 'notebook.pdf' : name,
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (mounted) toast(context, 'PDF ready: $name');
    } catch (_) {
      if (mounted) toast(context, 'Could not make the PDF.', error: true);
    }
  }
}

/// Record, replay and delete voice notes for a notebook. Sound stays on this device; only the list (title, length) is saved with the notebook.
class _RecordingsSheet extends StatefulWidget {
  const _RecordingsSheet({required this.nb, required this.onChanged});
  final Notebook nb;
  final VoidCallback onChanged;
  @override
  State<_RecordingsSheet> createState() => _RecordingsSheetState();
}

class _RecordingsSheetState extends State<_RecordingsSheet> {
  VoiceRecorder? rec;
  final player = VoicePlayer();
  Timer? tick;
  String? playing;
  int secs = 0;

  @override
  void initState() {
    super.initState();
    player.done.listen((_) {
      if (mounted) setState(() => playing = null);
    });
  }

  @override
  void dispose() {
    tick?.cancel();
    rec?.dispose();
    player.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final r = VoiceRecorder();
    bool ok;
    try {
      ok = await r.start();
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      await r.dispose();
      if (mounted)
        toast(
          context,
          'Microphone not available. Allow microphone access for Wrenote in your device settings.',
          error: true,
        );
      return;
    }
    await player.stop();
    setState(() {
      rec = r;
      secs = 0;
      playing = null;
    });
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (rec == null) return;
      setState(() => secs = rec!.seconds);
      if (secs >= maxRecordingSecs) _stop();
    });
  }

  Future<void> _stop() async {
    final r = rec;
    if (r == null) return;
    tick?.cancel();
    final wav = await r.stop();
    await r.dispose();
    setState(() => rec = null);
    final len = wavSeconds(wav);
    if (len < 1) {
      if (mounted) toast(context, 'That was too short to keep.');
      return;
    }
    final id = newId('rc');
    await AudioStore.put(id, wav);
    final n = widget.nb.recordings.length + 1;
    widget.nb.recordings.insert(
      0,
      Recording(id: id, title: 'Recording $n', secs: len),
    );
    widget.onChanged();
    if (mounted) setState(() {});
  }

  Future<void> _play(Recording r) async {
    if (playing == r.id) {
      await player.stop();
      setState(() => playing = null);
      return;
    }
    final wav = AudioStore.get(r.id);
    if (wav == null) {
      toast(
        context,
        'This recording is on another device. Sound is not synced.',
      );
      return;
    }
    await player.play(wav);
    setState(() => playing = r.id);
  }

  Future<void> _delete(Recording r) async {
    if (playing == r.id) await player.stop();
    await AudioStore.remove(r.id);
    widget.nb.recordings.remove(r);
    widget.onChanged();
    if (mounted) setState(() => playing = null);
  }

  String _t(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final list = widget.nb.recordings;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        22,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Voice recordings', style: serif(26)),
          const SizedBox(height: 4),
          const Text(
            'Record a lecture or your own explanation. Sound stays on this device and is not uploaded or synced. Up to 5 minutes each.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              NbBtn(
                rec == null ? 'Record' : 'Stop and save',
                onTap: rec == null ? _start : _stop,
              ),
              const SizedBox(width: 14),
              if (rec != null)
                Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: const BoxDecoration(
                        color: C.marker,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _t(secs),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (list.isEmpty) const Text('No recordings yet.'),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final r in list)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: C.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: C.line, width: 1),
                    ),
                    child: ListTile(
                      title: Text(
                        r.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${_t(r.secs)}${AudioStore.has(r.id) ? '' : ' · on another device'}',
                      ),
                      leading: IconButton(
                        tooltip: playing == r.id ? 'Stop' : 'Play',
                        icon: Icon(
                          playing == r.id
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline_rounded,
                          size: 30,
                        ),
                        onPressed: () => _play(r),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete recording',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _delete(r),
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
}
