import 'package:flutter/material.dart';
import 'gate.dart';
import 'models.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

/// The course path: units of levels, played in order, each with a short lesson and questions.
class PathView extends StatefulWidget {
  const PathView(this.s, {super.key});
  final Store s;
  @override
  State<PathView> createState() => _PathViewState();
}

class _PathViewState extends State<PathView> {
  final goal = TextEditingController();
  String level = 'Beginner', pace = 'Steady';
  bool busy = false;
  Store get s => widget.s;

  Future<void> _make() async {
    final title = goal.text.trim();
    if (title.isEmpty || !await aiReady(context, s)) return;
    setState(() => busy = true);
    final mat = s.notebooks.where((n) => n.title.toLowerCase().contains(title.toLowerCase())).map((n) => n.noteText).join('\n');
    final items = await guarded(context, () => Coach(Ai(s.cfg)).course(title, level, pace, mat));
    if (items != null) { s.course = items; s.courseGoal = title; s.changed(); }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _open(CourseItem it) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => LessonScreen(s, it)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => s.course.isEmpty ? _builder() : _path();

  Widget _builder() => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Centered(max: 640, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Course maker', style: h1(38)),
          const SizedBox(height: 6),
          const Text('Type any title. LearnLoop writes the units, lessons and questions for you.', style: TextStyle(color: C.mute, height: 1.4)),
          const SizedBox(height: 20),
          NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Lb('Course title'),
            const SizedBox(height: 8),
            NbField(controller: goal, hint: 'e.g. Calculus basics, Spanish for travel, How neural networks learn', onSubmitted: (_) => _make()),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final e in const ['Calculus basics', 'Python for beginners', 'How neural networks learn']) NbChip(e, onTap: () => setState(() => goal.text = e))]),
            const SizedBox(height: 16),
            const Lb('Your level'),
            const SizedBox(height: 8),
            Seg<String>(options: const {'Beginner': 'Beginner', 'Some': 'Some', 'Advanced': 'Advanced'}, value: level, onChanged: (v) => setState(() => level = v)),
            const SizedBox(height: 14),
            const Lb('Pace'),
            const SizedBox(height: 8),
            Seg<String>(options: const {'Relaxed': 'Relaxed', 'Steady': 'Steady', 'Intense': 'Intense'}, value: pace, onChanged: (v) => setState(() => pace = v)),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: NbBtn(busy ? 'Building your course…' : 'Build my course', busy: busy, onTap: _make)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: NbBtn('Try the sample course (no key needed)', primary: false, onTap: () { s.loadDemoCourse(); setState(() {}); })),
          ])),
        ])),
      );

  Widget _path() {
    final items = s.course;
    final doneN = items.where((i) => i.done).length;
    final current = items.indexWhere((i) => !i.done);
    final xp = items.fold<int>(0, (a, i) => a + (i.score > 0 ? i.score * 10 : 0));
    final units = <String, List<int>>{};
    for (var i = 0; i < items.length; i++) { units.putIfAbsent(items[i].module, () => []).add(i); }
    var ui = 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
      child: Centered(max: 520, child: Column(children: [
        Row(children: [
          Expanded(child: Text(s.courseGoal, maxLines: 2, overflow: TextOverflow.ellipsis, style: h1(30))),
          NbChip('$xp XP', fill: C.slip),
        ]),
        const SizedBox(height: 12),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: doneN / items.length, minHeight: 14, backgroundColor: C.track, color: C.green)),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: Text('$doneN of ${items.length} levels complete', style: const TextStyle(color: C.mute))),
        const SizedBox(height: 18),
        for (final e in units.entries) ...[
          Builder(builder: (_) {
            final color = C.covers[ui++ % 5];
            return Column(children: [
              Container(
                width: double.infinity, padding: const EdgeInsets.all(16), margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line, width: 1)),
                child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              for (var k = 0; k < e.value.length; k++) _node(e.value[k], k, current),
            ]);
          }),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 8),
        NbBtn('Start a new course', primary: false, small: true, onTap: () async {
          final y = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Replace this course?'), content: const Text('Your progress in it will be lost.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Replace'))]));
          if (y == true) { s.course = []; s.courseGoal = ''; s.changed(); setState(() {}); }
        }),
      ])),
    );
  }

  Widget _node(int i, int k, int current) {
    final it = s.course[i];
    final locked = current != -1 && i > current;
    final isCur = i == current;
    final offsets = [0.0, 50.0, 70.0, 50.0, 0.0, -50.0, -70.0, -50.0];
    final dx = offsets[k % 8];
    final fill = locked ? C.track : it.done ? C.green : C.accent;
    return Padding(
      padding: EdgeInsets.only(bottom: 22, left: dx > 0 ? dx * 2 : 0, right: dx < 0 ? -dx * 2 : 0),
      child: Column(children: [
        GestureDetector(
          onTap: locked ? () => toast(context, 'Finish the earlier levels first') : () => _open(it),
          child: Container(
            width: 84, height: 84,
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle, border: Border.all(color: locked ? C.line : C.blue, width: 2), boxShadow: locked ? null : [BoxShadow(color: C.blue.withValues(alpha: .25), blurRadius: 14, offset: const Offset(0, 5))]),
            child: Icon(locked ? Icons.lock_rounded : it.done ? Icons.check_rounded : Icons.star_rounded, size: 40, color: locked ? C.mute : it.done ? Colors.white : C.ink),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(width: 190, child: Text(it.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: locked ? C.mute : C.ink))),
        if (isCur) Padding(padding: const EdgeInsets.only(top: 6), child: NbChip('Start', on: true)),
        if (it.done) Text('${it.score}/${it.total} correct', style: const TextStyle(color: C.mute, fontSize: 12)),
      ]),
    );
  }
}

/// Learn the concept, then answer questions one by one with instant feedback.
class LessonScreen extends StatefulWidget {
  const LessonScreen(this.store, this.item, {super.key});
  final Store store;
  final CourseItem item;
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  int stage = 0; // 0 loading, 1 learn, 2 questions, 3 result
  int qi = 0, right = 0;
  int? picked;
  final typed = TextEditingController();
  bool? correct; // null until checked
  String? error;
  Store get s => widget.store;
  CourseItem get it => widget.item;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (it.loaded) { setState(() => stage = 1); return; }
    if (!await aiReady(context, s)) { if (mounted) Navigator.pop(context); return; }
    setState(() { stage = 0; error = null; });
    try {
      await Coach(Ai(s.cfg)).fillLesson(it, s.courseGoal);
      s.changed();
      if (mounted) setState(() => stage = 1);
    } on AiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not build this lesson. Try again.');
    }
  }

  Map<String, dynamic> get q => it.questions[qi];

  void _check() {
    bool ok;
    if (q['type'] == 'fill') {
      final t = typed.text.toLowerCase().trim();
      ok = (q['answers'] as List).any((a) => a == t || (double.tryParse(a) != null && double.tryParse(t) == double.tryParse(a)));
    } else {
      ok = picked == q['answer'];
    }
    setState(() { correct = ok; if (ok) right++; });
  }

  void _next() {
    if (qi + 1 >= it.questions.length) {
      final better = right > it.score;
      if (better) { it.score = right; it.total = it.questions.length; }
      s.log(it.done || right / it.questions.length >= .6 ? 'retest_pass' : 'retest_fail', it.title, 'Course: ${s.courseGoal}');
      s.changed();
      setState(() => stage = 3);
    } else {
      setState(() { qi++; picked = null; correct = null; typed.clear(); });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(
          backgroundColor: C.bg, elevation: 0, scrolledUnderElevation: 0,
          leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
          title: stage == 2 ? ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (qi + (correct != null ? 1 : 0)) / it.questions.length, minHeight: 14, backgroundColor: C.track, color: C.green)) : Text(it.title, style: serif(22), overflow: TextOverflow.ellipsis),
        ),
        body: SafeArea(child: Centered(max: 640, child: Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), child: _body()))),
      );

  Widget _body() {
    if (error != null) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!, textAlign: TextAlign.center), const SizedBox(height: 14), NbBtn('Try again', onTap: _load)]));
    switch (stage) {
      case 0:
        return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const CircularProgressIndicator(color: C.ink), const SizedBox(height: 16), Text('Writing your lesson…', style: serif(22))]));
      case 1:
        return Column(children: [
          Expanded(child: SingleChildScrollView(child: NbCard(color: C.slip, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Lb('Concept', color: C.ink),
            const SizedBox(height: 10),
            Text(it.title, style: serif(30, h: 1.15)),
            const SizedBox(height: 12),
            Text(it.concept, style: const TextStyle(fontSize: 17, height: 1.6)),
          ])))),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: NbBtn('Start questions', onTap: () => setState(() => stage = 2))),
        ]);
      case 2:
        return _question();
      default:
        final pass = it.questions.isNotEmpty && right / it.questions.length >= .6;
        return Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(pass ? Icons.emoji_events_rounded : Icons.refresh_rounded, size: 72, color: pass ? C.warn : C.mute),
          const SizedBox(height: 12),
          Text(pass ? 'Level complete' : 'Not quite yet', style: h1(34)),
          const SizedBox(height: 8),
          Text('$right of ${it.questions.length} correct · +${right * 10} XP', style: const TextStyle(fontSize: 17, color: C.mute)),
          const SizedBox(height: 8),
          Text(pass ? 'The next level is unlocked.' : 'You need 60% to move on. Read the concept again and retry.', textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 24),
          Wrap(spacing: 12, runSpacing: 10, alignment: WrapAlignment.center, children: [
            NbBtn('Retry', primary: false, onTap: () => setState(() { stage = 1; qi = 0; right = 0; picked = null; correct = null; typed.clear(); })),
            NbBtn(pass ? 'Continue' : 'Back to path', onTap: () => Navigator.pop(context)),
          ]),
        ])));
    }
  }

  Widget _question() {
    final isFill = q['type'] == 'fill';
    final checked = correct != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 8),
        Lb(isFill ? 'Type the answer' : 'Choose one'),
        const SizedBox(height: 10),
        Text(q['q'], style: serif(28, h: 1.25)),
        const SizedBox(height: 22),
        if (isFill)
          NbField(controller: typed, hint: 'Your answer', onChanged: (_) => setState(() {}), onSubmitted: (_) { if (!checked && typed.text.trim().isNotEmpty) _check(); })
        else
          for (var i = 0; i < (q['options'] as List).length; i++)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: NbRow(
              color: checked ? (i == q['answer'] ? const Color(0xFFC9F0D6) : i == picked ? const Color(0xFFFFD3C8) : C.panel) : (picked == i ? C.slip : C.panel),
              onTap: checked ? null : () => setState(() => picked = i),
              child: Row(children: [
                Container(width: 28, height: 28, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.line, width: 1)), child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13))),
                const SizedBox(width: 12),
                Expanded(child: Text((q['options'] as List)[i], style: const TextStyle(fontSize: 16, height: 1.35))),
              ]),
            )),
      ]))),
      if (checked)
        Container(
          width: double.infinity, margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: correct! ? const Color(0xFFC9F0D6) : const Color(0xFFFFD3C8), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line, width: 1)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(correct! ? 'Correct' : 'Not quite', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            if (!correct! && isFill) Text('Answer: ${(q['answers'] as List).first}', style: const TextStyle(fontWeight: FontWeight.w600)),
            if ('${q['why']}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${q['why']}', style: const TextStyle(height: 1.45))),
          ]),
        ),
      SizedBox(width: double.infinity, child: NbBtn(checked ? (qi + 1 >= it.questions.length ? 'Finish' : 'Continue') : 'Check', onTap: checked ? _next : ((isFill ? typed.text.trim().isNotEmpty : picked != null) ? _check : null))),
    ]);
  }
}
