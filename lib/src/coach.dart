import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'docview.dart';
import 'gate.dart';
import 'models.dart';
import 'services.dart';
import 'sim.dart';
import 'store.dart';
import 'buddy.dart';
import 'theme.dart';

class _Card {
  _Card(this.kind, this.data, [this.title = '']);
  final String kind; // text questions sim quiz
  final dynamic data;
  final String title;
}

/// The coach: Spotter slips, Wonder questions, Visualize simulations, Recall quizzes, and free questions.
class CoachPanel extends StatefulWidget {
  const CoachPanel({super.key, required this.store, required this.nb, required this.page, required this.onClose, required this.onShowFlag, required this.onCheck, required this.onPin, required this.status});
  final Store store;
  final Notebook nb;
  final NbPage page;
  final VoidCallback onClose, onCheck;
  final void Function(Flag) onShowFlag;
  final void Function(Sim) onPin;
  final String status;
  @override
  State<CoachPanel> createState() => CoachPanelState();
}

class CoachPanelState extends State<CoachPanel> {
  String chip = 'Spotter';
  final cards = <_Card>[];
  final input = TextEditingController();
  bool busy = false;

  Coach get _coach => Coach(Ai(widget.store.cfg));
  String get _context => '${widget.nb.noteText}\n${widget.page.allText}';

  /// Called by the notebook: run an action on the selected text.
  Future<void> run(String action, String text) async {
    if (!await aiReady(context, widget.store)) return;
    setState(() { busy = true; chip = action == 'wonder' ? 'Wonder' : action == 'simulate' ? 'Visualize' : action == 'quiz' ? 'Recall' : action == 'study' ? 'Study' : chip; });
    await guarded(context, () async {
      switch (action) {
        case 'explain': cards.insert(0, _Card('text', await _coach.explain(text, _context), 'Explained'));
        case 'wonder': cards.insert(0, _Card('questions', await _coach.wonder(text, _context), 'Wonder'));
        case 'simulate': cards.insert(0, _Card('sim', await _coach.simulate(text, _context), text));
        case 'study': cards.insert(0, _Card('note', await _coach.study(text, _context), Coach.studyKinds[text]?.$1 ?? 'Notes'));
        case 'quiz': cards.insert(0, _Card('quiz', await _coach.quiz(text.length > 60 ? text : _context, n: 4)));
      }
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> _ask() async {
    final q = input.text.trim();
    if (q.isEmpty || busy) return;
    if (!await aiReady(context, widget.store)) return;
    input.clear();
    if (chip == 'Visualize') { await run('simulate', q); return; }
    setState(() => busy = true);
    await guarded(context, () async {
      final nb = widget.nb;
      final ev = evidenceFor(nb);
      if (ev.isEmpty && widget.page.text.trim().length > 20) {
        final r = await Coach(Ai(widget.store.cfg)).explain(q, _context);
        cards.insert(0, _Card('text', r, q));
      } else {
        final m = await _coach.ask(nb, q);
        cards.insert(0, _Card('answer', m, q));
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final open = widget.page.flags.where((f) => f.status == 'open').toList();
    final chips = [if (s.agents['Spotter']!) 'Spotter', if (s.agents['Wonder']!) 'Wonder', if (s.agents['Visualizer']!) 'Visualize', if (s.agents['Recall']!) 'Recall', 'Study'];
    if (!chips.contains(chip) && chips.isNotEmpty) chip = chips.first;
    final shown = cards.where((c) => switch (chip) { 'Wonder' => c.kind == 'questions', 'Visualize' => c.kind == 'sim', 'Recall' => c.kind == 'quiz', 'Study' => c.kind == 'note', _ => c.kind == 'text' || c.kind == 'answer' }).toList();
    return Container(
      constraints: BoxConstraints(maxHeight: (MediaQuery.sizeOf(context).height * .62).clamp(320, 640).toDouble()),
      decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(28), border: Border.all(color: C.line, width: 1), boxShadow: softShadow),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Row(children: [
            Buddy(size: 44, mood: busy ? Mood.thinking : (open.isNotEmpty ? Mood.alert : Mood.happy)),
            const SizedBox(width: 10),
            const Text('Coach', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.status, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.mute, fontSize: 12))),
            IconButton(tooltip: 'Close', onPressed: widget.onClose, icon: const Icon(Icons.close_rounded)),
          ]),
        ),
        SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), child: Row(children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8, bottom: 6), child: NbChip(c, on: chip == c, onTap: () => setState(() => chip = c)))])),
        Flexible(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), children: [
            if (chip == 'Spotter') ...[
              if (open.isEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('No slips on this page. I check a moment after you stop writing.', style: TextStyle(color: C.mute, height: 1.5)),
                  const SizedBox(height: 10),
                  NbBtn('Check now', small: true, primary: false, onTap: widget.onCheck),
                ])),
              for (final f in open) _slip(f),
            ],
            if (chip == 'Wonder') _intro(busy, 'Select text on the page, then tap Wonder, or:', 'Wonder about this page', () => run('wonder', widget.page.text.trim().isEmpty ? widget.nb.title : widget.page.text), shown.isEmpty),
            if (chip == 'Visualize') _intro(busy, 'Say what to visualise below, or:', 'Visualise this page', () => run('simulate', widget.page.text.trim().isEmpty ? widget.nb.title : widget.page.text.split('\n').first), shown.isEmpty),
            if (chip == 'Recall') _intro(busy, 'Quizzes you from your own pages.', 'Quiz me', () => run('quiz', _context), shown.isEmpty),
            if (chip == 'Study') Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Turn your notes into something to study from. Each result can be added as a new page.', style: TextStyle(color: C.mute, height: 1.5)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final e in Coach.studyKinds.entries) NbBtn(e.value.$1, small: true, primary: false, onTap: busy ? null : () => run('study', e.key))]),
            ])),
            for (final c in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: _render(c)),
            if (busy) const Padding(padding: EdgeInsets.all(8), child: Align(alignment: Alignment.centerLeft, child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: C.ink)))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Row(children: [
            Expanded(child: NbField(controller: input, hint: chip == 'Visualize' ? 'Say what to visualise' : 'Ask about your notes and sources', onSubmitted: (_) => _ask())),
            const SizedBox(width: 8),
            NbBtn('', icon: Icons.arrow_upward_rounded, onTap: busy ? null : _ask),
          ]),
        ),
      ]),
    );
  }

  Widget _intro(bool busy, String text, String action, VoidCallback go, bool show) => !show
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(text, style: const TextStyle(color: C.mute, height: 1.5)), const SizedBox(height: 10), NbBtn(action, small: true, onTap: busy ? null : go)]));

  Widget _slip(Flag f) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: C.slip, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line, width: 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Lb(f.pattern.isNotEmpty ? 'Slip: ${f.pattern}' : 'Slip on your page', color: C.ink),
          const SizedBox(height: 6),
          Text(f.message, style: const TextStyle(fontSize: 14, height: 1.5)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            NbBtn('Show why', small: true, onTap: () => widget.onShowFlag(f)),
            if (widget.store.agents['Visualizer']!) NbBtn('Simulate it', small: true, primary: false, onTap: () => run('simulate', f.pattern.isNotEmpty ? f.pattern : f.message)),
          ]),
        ]),
      );

  Widget _render(_Card c) {
    switch (c.kind) {
      case 'text':
        return NbCard(shadow: false, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Lb(c.title.length > 40 ? '${c.title.substring(0, 40)}…' : c.title), const SizedBox(height: 6), Text(c.data as String, style: const TextStyle(height: 1.5))]));
      case 'note':
        final t = c.data as String;
        return NbCard(shadow: false, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Lb(c.title), const SizedBox(height: 6), SelectableText(t, style: const TextStyle(fontSize: 14, height: 1.55)), const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            NbBtn('Add as page', small: true, onTap: () { widget.nb.pages.add(NbPage(id: newId('pg'), text: '${c.title}\n\n$t')); widget.store.changed(); toast(context, 'Added as a new page'); }),
            NbBtn('Copy', small: true, primary: false, onTap: () { Clipboard.setData(ClipboardData(text: t)); toast(context, 'Copied'); }),
          ]),
        ]));
      case 'answer':
        final m = c.data as Msg;
        return NbCard(shadow: false, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Lb(c.title), const SizedBox(height: 6), Cited(m.text, m.refs, style: const TextStyle(fontSize: 14, height: 1.55))]));
      case 'questions':
        return NbCard(shadow: false, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Lb('Questions to think about'), for (final q in c.data as List<String>) Padding(padding: const EdgeInsets.only(top: 8), child: Text('• $q', style: const TextStyle(height: 1.45)))]));
      case 'sim':
        final sim = c.data as Sim;
        return SimCard(sim, onPin: () { widget.onPin(Sim.fromJson(sim.toJson())); toast(context, 'Pinned to the page'); }, onRerun: busy ? null : () => run('simulate', c.title));
      default:
        return QuizView((c.data as Map)['questions'] as List, onScore: (r, t) {
          widget.store.log(r >= t * .7 ? 'retest_pass' : 'retest_fail', widget.nb.concept, 'Recall quiz $r/$t');
        });
    }
  }
}

class _Face extends StatelessWidget {
  const _Face(this.size);
  final double size;
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: C.accent, shape: BoxShape.circle, border: Border.all(color: C.line, width: 1)), child: Icon(Icons.sentiment_satisfied_alt_rounded, size: size * .6, color: C.ink));
}

class CoachOrb extends StatelessWidget {
  const CoachOrb({super.key, required this.count, required this.bubble, required this.onTap});
  final int count;
  final String bubble;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
        if (bubble.isNotEmpty)
          Flexible(child: Container(constraints: const BoxConstraints(maxWidth: 240), margin: const EdgeInsets.only(right: 12), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line, width: 1), boxShadow: softShadow), child: Text(bubble, style: const TextStyle(fontSize: 14, height: 1.4)))),
        Semantics(button: true, label: count > 0 ? 'Open coach, $count to check' : 'Open coach', excludeSemantics: true, child: GestureDetector(
          onTap: onTap,
          child: Stack(clipBehavior: Clip.none, children: [
            Buddy(size: 76, mood: count > 0 ? Mood.alert : Mood.idle),
            if (count > 0) Positioned(top: -4, right: -4, child: Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(color: C.warn, shape: BoxShape.circle, border: Border.all(color: C.line, width: 1)), child: Text('$count', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)))),
          ]),
        )),
      ]);
}

/// Hint ladder: hint, question, similar example, and only then the answer.
Future<String?> showHints(BuildContext context, Store store, Notebook nb, NbPage page, Flag f) => showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30)), side: const BorderSide(color: C.line, width: 1)),
      builder: (ctx) => _HintSheet(store, nb, page, f),
    );

class _HintSheet extends StatefulWidget {
  const _HintSheet(this.store, this.nb, this.page, this.f);
  final Store store;
  final Notebook nb;
  final NbPage page;
  final Flag f;
  @override
  State<_HintSheet> createState() => _HintSheetState();
}

class _HintSheetState extends State<_HintSheet> {
  bool busy = false;
  static const labels = ['Give me a hint', 'Ask me a question', 'Show a similar example', 'Show the answer'];

  Future<void> _more() async {
    if (!await aiReady(context, widget.store)) return;
    setState(() => busy = true);
    final t = await guarded(context, () => Coach(Ai(widget.store.cfg)).hint(widget.f, widget.f.hints.length + 1, '${widget.page.text}\n${widget.nb.noteText}', profile: widget.store.learnerProfile(widget.f.concept.isNotEmpty ? widget.f.concept : widget.nb.concept)));
    if (t != null) { widget.f.hints.add(t); widget.store.changed(); }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.f;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          const Lb('The Coach noticed something'),
          const SizedBox(height: 10),
          Text(f.message, style: serif(24, h: 1.3)),
          if (f.quote.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Lb('Flagged text'),
            const SizedBox(height: 6),
            Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: C.slip, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.line, width: 1)), child: Text(f.quote, style: const TextStyle(fontSize: 16))),
          ],
          const SizedBox(height: 14),
          Text('Why: it looks like ${f.pattern.isEmpty ? 'a slip' : '"${f.pattern}"'}${f.concept.isEmpty ? '' : ' in ${f.concept}'}. The Coach can be wrong, so you decide.', style: const TextStyle(color: C.mute, height: 1.5)),
          const SizedBox(height: 16),
          if (f.hints.isEmpty) const Text('Look at this again before I help. Can you spot it?', style: TextStyle(height: 1.5, fontSize: 16)),
          for (final h in f.hints) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(h, style: const TextStyle(height: 1.55, fontSize: 16))),
          const SizedBox(height: 6),
          if (f.hints.length < 4) NbBtn(busy ? 'Thinking…' : labels[f.hints.length], busy: busy, onTap: _more) else NbBtn('I was wrong, retest me', onTap: () => Navigator.pop(context, 'confirmed')),
          const SizedBox(height: 18),
          NbCard(shadow: false, color: C.panel, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Think this is correct?', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Tell the Coach it is wrong. It will not flag this again and we count it as a false alarm.', style: TextStyle(color: C.mute, height: 1.4)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: NbBtn('This is correct, ignore the flag', onTap: () => Navigator.pop(context, 'disputed'))),
          ])),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            NbBtn('I fixed it', primary: false, small: true, onTap: () => Navigator.pop(context, 'fixed')),
            NbBtn('Dismiss for now', primary: false, small: true, onTap: () => Navigator.pop(context, 'dismissed')),
          ]),
        ]),
      ),
    );
  }
}

/// Same idea, new numbers: a fresh problem on the slip's pattern, graded from the student's steps.
Future<void> showRetest(BuildContext context, Store store, {required String pattern, required String concept}) => showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => _Retest(store, pattern, concept),
    );

class _Retest extends StatefulWidget {
  const _Retest(this.store, this.pattern, this.concept);
  final Store store;
  final String pattern, concept;
  @override
  State<_Retest> createState() => _RetestState();
}

class _RetestState extends State<_Retest> {
  String? problem;
  final steps = TextEditingController();
  Map<String, dynamic>? result;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!await aiReady(context, widget.store)) { if (mounted) Navigator.pop(context); return; }
    setState(() => busy = true);
    final p = await guarded(context, () => Coach(Ai(widget.store.cfg)).retestProblem(widget.pattern, widget.concept));
    if (!mounted) return;
    if (p == null) { Navigator.pop(context); return; }
    setState(() { problem = p; busy = false; });
  }

  Future<void> _check() async {
    setState(() => busy = true);
    final r = await guarded(context, () => Coach(Ai(widget.store.cfg)).gradeRetest(problem!, steps.text, widget.pattern));
    if (!mounted) return;
    if (r != null) {
      result = r;
      widget.store.log(r['correct'] == true ? 'retest_pass' : 'retest_fail', widget.concept, 'Retest: ${widget.pattern}');
    }
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: NbCard(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [const Expanded(child: Lb('Retest · same idea, new numbers')), IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded))]),
                if (problem == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: C.ink)))
                else ...[
                  Text(problem!, style: const TextStyle(fontSize: 21, height: 1.4)),
                  const SizedBox(height: 16),
                  const Lb('Your steps'),
                  const SizedBox(height: 8),
                  NbField(controller: steps, lines: 4, hint: 'Let u = …'),
                  const SizedBox(height: 14),
                  if (result != null)
                    Container(
                      padding: const EdgeInsets.all(14), margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(color: result!['correct'] == true ? const Color(0xFFC9F0D6) : C.slip, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line, width: 1)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(result!['correct'] == true ? 'Passed' : 'Not yet', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), const SizedBox(height: 4), Text('${result!['feedback']}', style: const TextStyle(height: 1.45))]),
                    ),
                  Row(children: [
                    NbBtn('Skip', primary: false, onTap: () => Navigator.pop(context)),
                    const Spacer(),
                    NbBtn(result == null ? 'Check my steps' : 'Done', busy: busy, onTap: busy || (result == null && steps.text.trim().isEmpty) ? null : (result == null ? _check : () => Navigator.pop(context))),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      );
}
