import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:convert';
import 'auth.dart';
import 'coach.dart';
import 'gate.dart';
import 'models.dart';
import 'notebook.dart';
import 'services.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen(this.store, {super.key, required this.account, required this.onSignOut});
  final Store store;
  final Account account;
  final VoidCallback onSignOut;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int ix = 0;
  Store get s => widget.store;
  static const nav = [('Library', Icons.menu_book_rounded), ('Growth', Icons.trending_up_rounded), ('Path', Icons.route_rounded), ('Check', Icons.fact_check_outlined), ('Settings', Icons.settings_rounded)];

  @override
  void initState() {
    super.initState();
    s.addListener(_r);
    if (!s.seenSetup) WidgetsBinding.instance.addPostFrameCallback((_) => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(s, first: true))));
  }

  void _r() { if (mounted) setState(() {}); }
  @override
  void dispose() { s.removeListener(_r); super.dispose(); }

  Widget _body() {
    switch (ix) {
      case 0: return Library(s);
      case 1: return Growth(s);
      case 2: return PathView(s);
      case 3: return CheckView(s);
      default: return SettingsScreen(s, embedded: true, onSignOut: widget.onSignOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 800;
    return Scaffold(
      backgroundColor: C.bg,
      bottomNavigationBar: wide ? null : Container(
        decoration: const BoxDecoration(color: C.panel, border: Border(top: BorderSide(color: C.ink, width: 2.5))),
        child: SafeArea(child: Row(children: [for (var i = 0; i < nav.length; i++) Expanded(child: InkWell(onTap: () => setState(() => ix = i), child: Container(padding: const EdgeInsets.symmetric(vertical: 10), color: ix == i ? C.accent : null, child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(nav[i].$2, color: C.ink), Text(nav[i].$1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700))]))))])),
      ),
      body: SafeArea(child: Row(children: [
        if (wide) Container(
          width: 220, padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(color: C.panel, border: Border(right: BorderSide(color: C.ink, width: 2.5))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LearnLoop', style: h1(26)),
            const SizedBox(height: 22),
            for (var i = 0; i < nav.length; i++) Padding(padding: const EdgeInsets.only(bottom: 8), child: NbRow(color: ix == i ? C.accent : C.panel, onTap: () => setState(() => ix = i), child: Row(children: [Icon(nav[i].$2, size: 20), const SizedBox(width: 10), Text(nav[i].$1, style: const TextStyle(fontWeight: FontWeight.w700))]))),
            const Spacer(),
            Text(widget.account.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(widget.account.email, style: const TextStyle(color: C.mute, fontSize: 12)),
            const SizedBox(height: 8),
            NbBtn('Sign out', small: true, primary: false, onTap: widget.onSignOut),
          ]),
        ),
        Expanded(child: _body()),
      ])),
    );
  }
}

class Library extends StatelessWidget {
  const Library(this.s, {super.key});
  final Store s;

  Future<void> _new(BuildContext context) async {
    final t = TextEditingController(), sub = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: Text('New notebook', style: serif(24)),
      content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [NbField(controller: t, hint: 'Title, e.g. Calculus: chain rule', autofocus: true), const SizedBox(height: 10), NbField(controller: sub, hint: 'Subject (optional)')])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), NbBtn('Create', small: true, onTap: () => Navigator.pop(c, true))],
    ));
    if (ok == true && t.text.trim().isNotEmpty && context.mounted) {
      final nb = s.add(t.text.trim(), sub.text.trim());
      Navigator.push(context, MaterialPageRoute(builder: (_) => NotebookScreen(s, nb)));
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Centered(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text('Library', style: h1(38))), NbBtn('New notebook', icon: Icons.add_rounded, onTap: () => _new(context))]),
          const SizedBox(height: 20),
          if (s.notebooks.isEmpty)
            NbCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Start your first notebook', style: serif(28)), const SizedBox(height: 8), const Text('Write or draw like paper. The Coach watches quietly and flags slips, and the Studio turns your sources into study material.', style: TextStyle(color: C.mute, height: 1.5)), const SizedBox(height: 16), Wrap(spacing: 12, runSpacing: 10, children: [NbBtn('New notebook', onTap: () => _new(context)), NbBtn('Try the demo notebook', primary: false, onTap: () { final nb = s.loadDemo(); Navigator.push(context, MaterialPageRoute(builder: (_) => NotebookScreen(s, nb))); })])]))
          else
            Wrap(spacing: 22, runSpacing: 22, children: [
              for (final nb in s.notebooks)
                SizedBox(width: 250, height: 190, child: Stack(children: [
                  NbCard(color: C.covers[nb.color % 5], onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotebookScreen(s, nb))), child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (nb.subject.isNotEmpty) Lb(nb.subject, color: C.ink),
                    const SizedBox(height: 6),
                    Text(nb.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: serif(24, h: 1.15)),
                    const Spacer(),
                    Text('${nb.pages.length} page${nb.pages.length == 1 ? '' : 's'} · ${nb.sources.length} source${nb.sources.length == 1 ? '' : 's'}', style: const TextStyle(fontSize: 13)),
                  ]))),
                  Positioned(right: 4, top: 4, child: IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline_rounded, size: 20), onPressed: () async {
                    final y = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: Text('Delete "${nb.title}"?'), content: const Text('This cannot be undone.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
                    if (y == true) s.remove(nb);
                  })),
                ])),
            ]),
        ])),
      );
}

class Growth extends StatelessWidget {
  const Growth(this.s, {super.key});
  final Store s;
  @override
  Widget build(BuildContext context) {
    final cs = s.concepts;
    final pats = s.patterns.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Centered(max: 860, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Growth', style: h1(38)),
        const SizedBox(height: 6),
        const Text('Mastery comes from what you proved, not from time spent.', style: TextStyle(color: C.mute)),
        const SizedBox(height: 20),
        if (cs.isEmpty) const NbCard(child: Text('Nothing yet. Write in a notebook and fix a slip or pass a retest.')),
        for (final c in cs) Padding(padding: const EdgeInsets.only(bottom: 14), child: NbCard(shadow: false, padding: const EdgeInsets.all(16), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 8),
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: s.level(c) / 4, minHeight: 12, backgroundColor: C.track, color: C.green)),
          ])),
          const SizedBox(width: 14),
          NbChip(levelNames[s.level(c)], fill: s.level(c) >= 3 ? C.green : C.slip),
        ]))),
        if (pats.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Your slip patterns', style: serif(26)),
          const SizedBox(height: 10),
          for (final p in pats.take(8)) Padding(padding: const EdgeInsets.only(bottom: 8), child: NbRow(child: Row(children: [Expanded(child: Text(p.key, style: const TextStyle(fontWeight: FontWeight.w600))), Text('${p.value}×', style: const TextStyle(fontWeight: FontWeight.w800))]))),
        ],
        const SizedBox(height: 20),
        if (s.evidence.isNotEmpty) ...[
          Text('Recent proof', style: serif(26)),
          const SizedBox(height: 10),
          for (final e in s.evidence.take(12)) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('${e.kind.replaceAll('_', ' ')} · ${e.concept}${e.text.isNotEmpty && e.kind != 'page' ? ' · ${e.text}' : ''}', style: const TextStyle(color: C.mute))),
        ],
      ])),
    );
  }
}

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
    if (goal.text.trim().isEmpty || !await aiReady(context, s)) return;
    setState(() => busy = true);
    final mat = s.notebooks.map((n) => '${n.title}: ${n.noteText}').join('\n').trim();
    final items = await guarded(context, () => Coach(Ai(s.cfg)).course(goal.text.trim(), level, pace, mat));
    if (items != null) { s.course = items; s.courseGoal = goal.text.trim(); s.changed(); }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final mods = <String, List<CourseItem>>{};
    for (final c in s.course) { mods.putIfAbsent(c.module, () => []).add(c); }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Centered(max: 860, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Path', style: h1(38)),
        const SizedBox(height: 16),
        NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Lb('Course maker'),
          const SizedBox(height: 8),
          NbField(controller: goal, hint: 'What do you want to learn?'),
          const SizedBox(height: 12),
          Wrap(spacing: 14, runSpacing: 10, children: [
            Seg<String>(options: const {'Beginner': 'Beginner', 'Some': 'Some', 'Advanced': 'Advanced'}, value: level, onChanged: (v) => setState(() => level = v)),
            Seg<String>(options: const {'Relaxed': 'Relaxed', 'Steady': 'Steady', 'Intense': 'Intense'}, value: pace, onChanged: (v) => setState(() => pace = v)),
          ]),
          const SizedBox(height: 14),
          NbBtn('Build my course', busy: busy, onTap: _make),
        ])),
        const SizedBox(height: 22),
        if (s.course.isEmpty) const Text('No course yet.', style: TextStyle(color: C.mute)),
        for (final m in mods.entries) ...[
          Padding(padding: const EdgeInsets.only(top: 8, bottom: 8), child: Lb(m.key)),
          for (final it in m.value) Padding(padding: const EdgeInsets.only(bottom: 8), child: NbRow(child: Row(children: [Expanded(child: Text(it.title, style: const TextStyle(fontWeight: FontWeight.w600))), NbChip(it.kind.toLowerCase(), fill: it.kind == 'RETEST' ? C.slip : C.panel)]))),
        ],
      ])),
    );
  }
}

/// Paste or photograph working; find the first step that breaks.
class CheckView extends StatefulWidget {
  const CheckView(this.s, {super.key});
  final Store s;
  @override
  State<CheckView> createState() => _CheckViewState();
}

class _CheckViewState extends State<CheckView> {
  final steps = TextEditingController(), concept = TextEditingController(), image = TextEditingController();
  Map<String, dynamic>? r;
  bool busy = false;
  String? photo; // base64 of a picked image
  String? photoName;
  Store get s => widget.s;

  Future<void> _pick() async {
    final f = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final bytes = f?.files.single.bytes;
    if (bytes == null) return;
    if (bytes.length > 4 * 1024 * 1024) { if (mounted) toast(context, 'Pick an image under 4 MB'); return; }
    setState(() { photo = base64Encode(bytes); photoName = f!.files.single.name; });
  }

  Future<void> _go() async {
    if ((steps.text.trim().isEmpty && photo == null) || !await aiReady(context, s)) return;
    setState(() { busy = true; r = null; });
    final d = await guarded(context, () => Coach(Ai(s.cfg)).diagnose(steps.text, concept.text.trim(), imagePng: photo));
    if (d != null) {
      r = d;
      if (d['break'] >= 0) s.log('slip', '${d['concept']}', '${d['pattern']}');
      s.changed();
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final steps2 = (r?['steps'] as List?) ?? [];
    final br = r?['break'] as int? ?? -1;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Centered(max: 760, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Check my working', style: h1(38)),
        const SizedBox(height: 6),
        const Text('One step per line. I find the first step that breaks.', style: TextStyle(color: C.mute)),
        const SizedBox(height: 16),
        NbField(controller: concept, hint: 'Concept (optional)'),
        const SizedBox(height: 10),
        NbField(controller: steps, lines: 7, hint: '2x + 3 = 11\n2x = 14\nx = 7'),
        const SizedBox(height: 14),
        Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          NbBtn('Find the break', busy: busy, onTap: _go),
          NbBtn(photo == null ? 'Use a photo' : 'Change photo', primary: false, icon: Icons.photo_camera_outlined, onTap: _pick),
          if (photo != null) Text(photoName ?? 'photo attached', style: const TextStyle(color: C.mute)),
        ]),
        if (r != null) ...[
          const SizedBox(height: 22),
          for (var i = 0; i < steps2.length; i++)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: NbRow(color: br < 0 ? const Color(0xFFC9F0D6) : i == br ? const Color(0xFFFFD3C8) : i > br ? C.track : const Color(0xFFC9F0D6), child: Row(children: [Expanded(child: Text('${steps2[i]['text']}')), Text(br < 0 || i < br ? 'ok' : i == br ? 'break' : 'built on break', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))]))),
          const SizedBox(height: 10),
          if (br < 0) const Text('Every step holds up.', style: TextStyle(fontWeight: FontWeight.w700)) else ...[
            Text('${r!['explanation']}', style: const TextStyle(fontSize: 16, height: 1.5)),
            const SizedBox(height: 12),
            NbBtn('Retest me on this', onTap: () => showRetest(context, s, pattern: '${r!['pattern']}', concept: '${r!['concept']}')),
          ],
        ],
      ])),
    );
  }
}
