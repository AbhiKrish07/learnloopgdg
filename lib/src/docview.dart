import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'audio.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'sim.dart';
import 'theme.dart';

void showPaper(BuildContext context, Paper x) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30)), side: const BorderSide(color: C.line, width: 1)),
      builder: (_) => DraggableScrollableSheet(
        expand: false, initialChildSize: .6, maxChildSize: .92,
        builder: (_, scroll) => ListView(controller: scroll, padding: const EdgeInsets.all(24), children: [
          Lb(x.kind == 'note' ? 'Your text' : 'Source'),
          const SizedBox(height: 8),
          Text(x.title, style: serif(26, h: 1.2)),
          const SizedBox(height: 8),
          Text(x.meta, style: const TextStyle(color: C.mute, height: 1.4)),
          const SizedBox(height: 18),
          const Lb('Text'),
          const SizedBox(height: 8),
          Text(x.passages.isEmpty ? x.abstract : x.abstract.isEmpty ? (x.kind == 'doc' ? 'The text, by section:' : 'Text extracted from the PDF, by page:') : x.abstract, style: const TextStyle(height: 1.6, fontSize: 15)),
          for (final ps in x.passages.where((p) => (p['text'] as String).isNotEmpty).take(60)) Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Lb('Page ${ps['page']}'), const SizedBox(height: 4), Text(ps['text'], style: const TextStyle(height: 1.55, fontSize: 14))])),
          const SizedBox(height: 18),
          if (x.doi.isNotEmpty || x.url.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: NbBtn('Open paper', primary: false, icon: Icons.open_in_new_rounded, onTap: () => launchUrl(Uri.parse(x.doi.isNotEmpty ? x.doi : x.url)))),
        ]),
      ),
    );

/// Text with [n] markers drawn as small tappable citation chips.
class Cited extends StatelessWidget {
  const Cited(this.text, this.refs, {super.key, this.style});
  final String text;
  final List<Paper> refs;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    final bold = RegExp(r'\*\*(.+?)\*\*');
    void plain(String s) {
      var at = 0;
      for (final m in bold.allMatches(s)) {
        if (m.start > at) spans.add(TextSpan(text: s.substring(at, m.start)));
        spans.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
        at = m.end;
      }
      if (at < s.length) spans.add(TextSpan(text: s.substring(at)));
    }
    var at = 0;
    for (final m in RegExp(r'\[(\d+)\]').allMatches(text)) {
      if (m.start > at) plain(text.substring(at, m.start));
      final n = int.parse(m.group(1)!);
      if (n >= 1 && n <= refs.length) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: GestureDetector(
              onTap: () => showPaper(context, refs[n - 1]),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: C.green, borderRadius: BorderRadius.circular(6), border: Border.all(color: C.line, width: 1)),
                child: Text('$n', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: C.ink)),
              ),
            ),
          ),
        ));
      }
      at = m.end;
    }
    if (at < text.length) plain(text.substring(at));
    return Text.rich(TextSpan(children: spans), style: style ?? const TextStyle(fontSize: 16, height: 1.7));
  }
}

class DocView extends StatelessWidget {
  const DocView(this.a, {super.key});
  final Artifact a;
  @override
  Widget build(BuildContext context) {
    final text = a.data['text'] as String;
    final refs = [for (final r in (a.data['refs'] as List)) Paper.fromJson(r)];
    final dropped = a.data['dropped'] as int? ?? 0;
    Widget line(String l) {
      if (l.trim().isEmpty) return const SizedBox(height: 6);
      if (l.startsWith('# ')) return Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(l.substring(2), style: h1(34)));
      if (l.startsWith('## ')) return Padding(padding: const EdgeInsets.only(top: 20, bottom: 6), child: Text(l.substring(3), style: serif(25)));
      if (l.startsWith('- ')) {
        return Padding(padding: const EdgeInsets.only(bottom: 8, left: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 10, right: 10), child: Icon(Icons.circle, size: 6, color: C.accent)),
          Expanded(child: Cited(l.substring(2), refs)),
        ]));
      }
      if (l.startsWith('_') && l.endsWith('_') && l.length > 2) return Text(l.substring(1, l.length - 1), style: const TextStyle(fontSize: 16, height: 1.6, color: C.mute, fontStyle: FontStyle.italic));
      return Cited(l, refs);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 10, children: [
        NbBtn('Copy', primary: false, small: true, icon: Icons.copy_rounded, onTap: () {
          Clipboard.setData(ClipboardData(text: '${text.trimRight()}\n\n## References\n\n${[for (var i = 0; i < refs.length; i++) '${i + 1}. ${refs[i].apa}'].join('\n')}\n'));
          toast(context, 'Copied as Markdown');
        }),
      ]),
      const SizedBox(height: 16),
      NbCard(padding: const EdgeInsets.fromLTRB(26, 26, 26, 28), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final l in text.split('\n')) line(l),
        const SizedBox(height: 24),
        const Divider(color: C.ink, thickness: 1.5),
        const SizedBox(height: 14),
        const Lb('References'),
        const SizedBox(height: 10),
        for (var i = 0; i < refs.length; i++)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: GestureDetector(onTap: () => showPaper(context, refs[i]), child: Text('${i + 1}. ${refs[i].apa}', style: const TextStyle(fontSize: 13.5, height: 1.5, color: C.mute)))),
      ])),
      const SizedBox(height: 14),
      Text('Built from the text of your sources and notes only.${dropped > 0 ? ' $dropped item${dropped == 1 ? '' : 's'} without a supporting source ${dropped == 1 ? 'was' : 'were'} removed.' : ''} Check claims against the full papers before you cite them.',
          style: const TextStyle(color: C.mute, fontSize: 12.5, height: 1.5)),
    ]);
  }
}

class FlashView extends StatefulWidget {
  const FlashView(this.cards, {super.key, this.onReview, this.isDue, this.onStory});
  final List cards;
  /// Called when the learner says whether they knew a card; index of the card and the answer. Drives spaced repetition.
  final void Function(int index, bool knewIt)? onReview;
  final bool Function(int index)? isDue;
  final void Function(Map card)? onStory;
  @override
  State<FlashView> createState() => _FlashViewState();
}

class _FlashViewState extends State<FlashView> {
  int i = 0;
  bool back = false;
  void _rate(bool knew) {
    widget.onReview!(i, knew);
    setState(() { if (i < widget.cards.length - 1) i++; back = false; });
  }
  @override
  Widget build(BuildContext context) {
    final c = widget.cards[i] as Map;
    return Column(children: [
      GestureDetector(
        onTap: () => setState(() => back = !back),
        child: Container(
          height: 260, width: double.infinity, padding: const EdgeInsets.all(28), alignment: Alignment.center,
          decoration: BoxDecoration(color: back ? C.slip : C.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line, width: 1), boxShadow: softShadow),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Lb(back ? 'Answer' : 'Question · tap to flip'),
            const SizedBox(height: 14),
            Text(back ? c['back'] : c['front'], textAlign: TextAlign.center, style: serif(26, h: 1.3)),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      if (widget.isDue != null) Text(widget.isDue!(i) ? 'Due for review' : 'Not due yet. Come back later.', style: const TextStyle(color: C.mute, fontSize: 12)),
      if (back && widget.onReview != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            NbBtn('Missed it', primary: false, small: true, onTap: () => _rate(false)),
            const SizedBox(width: 12),
            NbBtn('Knew it', small: true, onTap: () => _rate(true)),
          ]),
        ),
      if (widget.onStory != null) TextButton(onPressed: () => widget.onStory!(c), child: const Text('Make a Story card')),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        NbBtn('Back', primary: false, onTap: i == 0 ? null : () => setState(() { i--; back = false; })),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text('${i + 1} / ${widget.cards.length}', style: const TextStyle(fontWeight: FontWeight.w700))),
        NbBtn('Next', onTap: i == widget.cards.length - 1 ? null : () => setState(() { i++; back = false; })),
      ]),
    ]);
  }
}

class QuizView extends StatefulWidget {
  const QuizView(this.questions, {super.key, this.onScore});
  final List questions;
  final void Function(int right, int total)? onScore;
  @override
  State<QuizView> createState() => _QuizViewState();
}

class _QuizViewState extends State<QuizView> {
  final picked = <int, int>{};
  @override
  Widget build(BuildContext context) {
    final done = picked.length == widget.questions.length;
    final right = [for (final e in picked.entries) if ((widget.questions[e.key] as Map)['answer'] == e.value) 1].length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var qi = 0; qi < widget.questions.length; qi++) ...[
        NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Lb('Question ${qi + 1}'),
          const SizedBox(height: 8),
          Text((widget.questions[qi] as Map)['q'], style: const TextStyle(fontSize: 18, height: 1.4, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          for (var oi = 0; oi < ((widget.questions[qi] as Map)['options'] as List).length; oi++)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: _opt(qi, oi)),
          if (picked.containsKey(qi) && ((widget.questions[qi] as Map)['why'] as String).isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text((widget.questions[qi] as Map)['why'], style: const TextStyle(color: C.mute, height: 1.4))),
        ])),
        const SizedBox(height: 14),
      ],
      if (done) NbCard(color: C.slip, child: Text('You got $right of ${widget.questions.length}.', style: serif(26))),
    ]);
  }

  Widget _opt(int qi, int oi) {
    final q = widget.questions[qi] as Map;
    final chosen = picked[qi];
    final isAnswer = q['answer'] == oi;
    Color fill = C.panel;
    if (chosen != null) { if (isAnswer) { fill = const Color(0xFFC9F0D6); } else if (chosen == oi) { fill = const Color(0xFFFFD3C8); } }
    return NbRow(
      color: fill,
      onTap: chosen != null ? null : () {
        setState(() => picked[qi] = oi);
        if (picked.length == widget.questions.length) {
          widget.onScore?.call([for (final e in picked.entries) if ((widget.questions[e.key] as Map)['answer'] == e.value) 1].length, widget.questions.length);
        }
      },
      child: Text((q['options'] as List)[oi], style: const TextStyle(fontSize: 15, height: 1.35)),
    );
  }
}

class MindView extends StatelessWidget {
  const MindView(this.data, {super.key});
  final Map data;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        NbCard(color: C.accent, child: Text('${data['root']}', style: serif(30))),
        const SizedBox(height: 16),
        Wrap(spacing: 16, runSpacing: 16, children: [
          for (var i = 0; i < (data['branches'] as List).length; i++)
            SizedBox(
              width: 280,
              child: NbCard(color: C.covers[i % 5], padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${(data['branches'] as List)[i]['name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                const SizedBox(height: 8),
                for (final c in ((data['branches'] as List)[i]['children'] as List))
                  Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Padding(padding: EdgeInsets.only(top: 7, right: 8), child: Icon(Icons.circle, size: 5)), Expanded(child: Text('$c', style: const TextStyle(height: 1.35)))])),
              ])),
            ),
        ]),
      ]);
}

Widget artifactBody(Artifact a, {void Function(int, int)? onScore, Future<void> Function()? onMakeAudio, WavPlayer? player, void Function(int, bool)? onReview, bool Function(int)? isDue, void Function(Map)? onStory}) {
  switch (a.kind) {
    case 'audio': return AudioView(a, onMake: onMakeAudio, player: player);
    case 'feed': return FeedView(a.data['cards'] as List, onScore: onScore);
    case 'flashcards': return FlashView(a.data['cards'] as List, onReview: onReview, isDue: isDue, onStory: onStory);
    case 'quiz': return QuizView(a.data['questions'] as List, onScore: onScore);
    case 'mindmap': return MindView(a.data);
    case 'sim': return SimCard(Sim.fromJson(a.data), badge: '');
    default: return DocView(a);
  }
}


/// A scrollable study feed: swipe up for the next card. Cards are key ideas, flashcards and quick questions.
class FeedView extends StatefulWidget {
  const FeedView(this.cards, {super.key, this.onScore});
  final List cards;
  final void Function(int right, int total)? onScore;
  @override
  State<FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<FeedView> {
  final ctl = PageController();
  final picked = <int, int>{};
  final flipped = <int>{};
  int at = 0;

  int get _questions => widget.cards.where((c) => (c as Map)['type'] == 'question').length;

  @override
  void dispose() { ctl.dispose(); super.dispose(); }

  void _go(int to) {
    if (to < 0 || to >= widget.cards.length) return;
    ctl.animateToPage(to, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _answer(int i, int o) {
    setState(() => picked[i] = o);
    if (picked.length == _questions) {
      final right = picked.entries.where((e) => (widget.cards[e.key] as Map)['answer'] == e.value).length;
      widget.onScore?.call(right, _questions);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = (MediaQuery.sizeOf(context).height * .68).clamp(420.0, 640.0);
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Column(children: [
      Row(children: [
        Text('${at + 1} of ${widget.cards.length}', style: const TextStyle(color: C.mute, fontWeight: FontWeight.w600)),
        const Spacer(),
        IconButton(tooltip: 'Previous card', onPressed: at > 0 ? () => _go(at - 1) : null, icon: const Icon(Icons.keyboard_arrow_up_rounded)),
        IconButton(tooltip: 'Next card', onPressed: at < widget.cards.length - 1 ? () => _go(at + 1) : null, icon: const Icon(Icons.keyboard_arrow_down_rounded)),
      ]),
      SizedBox(
        height: h,
        child: PageView.builder(
          controller: ctl,
          scrollDirection: Axis.vertical,
          itemCount: widget.cards.length,
          onPageChanged: (i) => setState(() => at = i),
          itemBuilder: (_, i) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: _card(i)),
        ),
      ),
      const SizedBox(height: 6),
      Text(at == widget.cards.length - 1 ? (_questions > 0 && picked.length == _questions ? 'You reached the end.' : 'Last card') : 'Swipe up for the next card', style: const TextStyle(color: C.mute, fontSize: 13)),
    ])));
  }

  Widget _card(int i) {
    final c = widget.cards[i] as Map;
    final type = c['type'] as String;
    final color = C.covers[i % 5];
    final label = switch (type) { 'fact' => 'Key idea', 'flash' => 'Flashcard', _ => 'Quick question' };
    Widget body;
    if (type == 'question') {
      final chosen = picked[i];
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c['title'], style: serif(26, h: 1.2)),
        const SizedBox(height: 16),
        for (var o = 0; o < (c['options'] as List).length; o++)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: NbRow(
            color: chosen == null ? C.panel : c['answer'] == o ? const Color(0xFFC9F0D6) : chosen == o ? const Color(0xFFFFD3C8) : C.panel,
            onTap: chosen != null ? null : () => _answer(i, o),
            child: Text((c['options'] as List)[o], style: const TextStyle(fontSize: 15, height: 1.3)),
          )),
        if (chosen != null && (c['text'] as String).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(c['text'], style: const TextStyle(height: 1.4))),
      ]);
    } else if (type == 'flash') {
      final back = flipped.contains(i);
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => back ? flipped.remove(i) : flipped.add(i)),
        child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(back ? c['text'] : c['title'], style: serif(back ? 24 : 28, h: 1.25)),
          const SizedBox(height: 16),
          Text(back ? 'Tap to see the question' : 'Tap to see the answer', style: const TextStyle(color: C.mute, fontSize: 13)),
        ])),
      );
    } else {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c['title'], style: serif(30, h: 1.15)),
        const SizedBox(height: 14),
        Text(c['text'], style: const TextStyle(fontSize: 19, height: 1.5)),
      ]);
    }
    return Container(
      key: ValueKey('feed$i'),
      width: double.infinity,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(30), boxShadow: softShadow),
      child: LayoutBuilder(builder: (_, box) => SingleChildScrollView(physics: const ClampingScrollPhysics(), child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight), child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Lb(label, color: C.ink),
        const SizedBox(height: 14),
        body,
      ])))),
    );
  }
}


/// An audio overview: a two-host conversation about the sources. The words are always shown; the sound lives on this device.
class AudioView extends StatefulWidget {
  const AudioView(this.a, {super.key, this.onMake, this.player});
  final Artifact a;
  final Future<void> Function()? onMake;
  final WavPlayer? player;
  @override
  State<AudioView> createState() => _AudioViewState();
}

class _AudioViewState extends State<AudioView> {
  late final WavPlayer player = widget.player ?? VoicePlayer();
  StreamSubscription<void>? _sub;
  bool playing = false, making = false;
  String error = '';

  List get turns => widget.a.data['turns'] as List;
  Uint8List? get sound => AudioStore.get(widget.a.id);

  @override
  void initState() {
    super.initState();
    _sub = player.done.listen((_) { if (mounted) setState(() => playing = false); });
  }

  @override
  void dispose() { _sub?.cancel(); player.stop(); player.dispose(); super.dispose(); }

  Future<void> _toggle() async {
    if (playing) { await player.stop(); setState(() => playing = false); return; }
    final w = sound;
    if (w == null) return;
    setState(() => playing = true);
    await player.play(w);
  }

  Future<void> _make() async {
    final f = widget.onMake;
    if (f == null || making) return;
    setState(() { making = true; error = ''; });
    try {
      await f();
    } catch (e) {
      error = '$e'.replaceFirst('AiException: ', '');
    }
    if (mounted) setState(() => making = false);
  }

  @override
  Widget build(BuildContext context) {
    final w = sound;
    final secs = w == null ? 0 : wavSeconds(w, rate: speechRate);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      NbCard(color: C.covers[1], child: Row(children: [
        GestureDetector(
          onTap: w == null ? null : _toggle,
          child: Semantics(button: true, label: playing ? 'Stop' : 'Play', child: Container(width: 64, height: 64, decoration: BoxDecoration(color: w == null ? C.track : C.ink, shape: BoxShape.circle), child: Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded, color: w == null ? C.mute : Colors.white, size: 34))),
        ),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Lb('Audio overview', color: C.ink),
          const SizedBox(height: 4),
          Text(widget.a.title, style: serif(24, h: 1.15)),
          const SizedBox(height: 4),
          Text(w == null ? 'No sound on this device yet. The conversation is below.' : '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')} · Alex and Sam', style: const TextStyle(fontSize: 13)),
        ])),
      ])),
      if (w == null && widget.onMake != null) Padding(padding: const EdgeInsets.only(top: 12), child: NbBtn(making ? 'Making the audio…' : 'Make the audio', icon: Icons.graphic_eq_rounded, busy: making, onTap: making ? null : _make)),
      if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error, style: const TextStyle(color: C.bad, height: 1.4))),
      const SizedBox(height: 18),
      Text('Conversation', style: serif(24)),
      const SizedBox(height: 8),
      for (final t in turns) Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: NbCard(shadow: false, color: (t as Map)['who'] == 'Alex' ? C.panel : C.slip, padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Lb('${t['who']}'),
          const SizedBox(height: 4),
          Text('${t['text']}', style: const TextStyle(height: 1.45)),
        ])),
      ),
      const Text('The sound is made on this device only and is not shared or synced. Generated from your sources; it can be wrong, so check the sources.', style: TextStyle(color: C.mute, fontSize: 12, height: 1.4)),
    ]);
  }
}
