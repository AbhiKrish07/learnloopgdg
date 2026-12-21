import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'progress.dart';
import 'store.dart';
import 'theme.dart';

/// What a Story card says. Eight kinds, each with its own layout of the same few fields.
enum StoryKind { quote, highlight, flashcard, formula, quiz, streak, progress, completion }

const storyKindNames = {
  StoryKind.quote: 'Quote',
  StoryKind.highlight: 'Highlight',
  StoryKind.flashcard: 'Flashcard',
  StoryKind.formula: 'Formula',
  StoryKind.quiz: 'Quiz',
  StoryKind.streak: 'Streak',
  StoryKind.progress: 'Progress',
  StoryKind.completion: 'Completion',
};

/// Five looks. Each is a background, a text colour and an accent.
class StoryTemplate {
  const StoryTemplate(this.name, this.bg, this.bg2, this.fg, this.accent);
  final String name;
  final Color bg, bg2, fg, accent;
}

const storyTemplates = [
  StoryTemplate('Cream', Color(0xFFF5EFEB), Color(0xFFEBD37A), Color(0xFF1E1C1A), Color(0xFFC87D55)),
  StoryTemplate('Midnight', Color(0xFF16213E), Color(0xFF0F3460), Color(0xFFF5EFEB), Color(0xFFEBD37A)),
  StoryTemplate('Sunrise', Color(0xFFFFD6A5), Color(0xFFFFADAD), Color(0xFF3A1F1A), Color(0xFF8A2F1B)),
  StoryTemplate('Sage', Color(0xFFCFE1C6), Color(0xFFA7C4A0), Color(0xFF1B2E20), Color(0xFF3D7953)),
  StoryTemplate('Ink', Color(0xFF1E1C1A), Color(0xFF3A3632), Color(0xFFF5EFEB), Color(0xFFC87D55)),
];

const storyFonts = {'Serif': 'Georgia', 'Sans': 'Helvetica', 'Mono': 'Courier', 'Hand': 'cursive'};

/// Everything that decides how one card looks. Pure data, so it can be tested without drawing anything.
class StoryStyle {
  StoryStyle({this.template = 0, this.font = 'Serif', this.name = '', this.brand = 'Wrenote', this.link = '', this.accentOverride});
  int template;
  String font, name, brand, link;
  Color? accentOverride;
  StoryTemplate get t => storyTemplates[template.clamp(0, storyTemplates.length - 1)];
  Color get accent => accentOverride ?? t.accent;
  String get family => storyFonts[font] ?? 'Georgia';
}

/// The words on a card.
class StoryContent {
  StoryContent(this.kind, this.title, this.body, {this.detail = '', this.big = ''});
  final StoryKind kind;
  final String title, body, detail, big; // big: a large figure such as "7" days or "82%"
}

StoryContent streakStory(Store s) => StoryContent(StoryKind.streak, 'Day streak', 'Proving what I know, a little every day.', big: '${s.streak}', detail: '${s.xp} XP · level ${xpLevel(s.xp)}');

StoryContent progressStory(Store s) {
  final cs = [for (final c in s.concepts) if (s.level(c) > 0) c]..sort((a, b) => s.level(b).compareTo(s.level(a)));
  final top = cs.take(3).map((c) => '$c · ${levelNames[s.level(c)].toLowerCase()}').join('\n');
  return StoryContent(StoryKind.progress, 'My progress', top.isEmpty ? 'Just getting started.' : top, big: '${cs.length}', detail: 'topics started');
}

/// The card, drawn at a fixed 1080 x 1920 and scaled to fit, so the exported picture is always 9:16.
class StoryCardView extends StatelessWidget {
  const StoryCardView(this.content, this.style, {super.key});
  final StoryContent content;
  final StoryStyle style;
  static const w = 1080.0, h = 1920.0;

  @override
  Widget build(BuildContext context) {
    final t = style.t;
    final ts = TextStyle(fontFamily: style.family, color: t.fg, height: 1.25);
    final k = content.kind;
    final big = content.big.isNotEmpty;
    return SizedBox(
      width: w,
      height: h,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [t.bg, t.bg2])),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(90, 140, 90, 110),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 14), decoration: BoxDecoration(color: style.accent, borderRadius: BorderRadius.circular(40)),
                child: Text(storyKindNames[k]!.toUpperCase(), style: ts.copyWith(fontSize: 34, letterSpacing: 4, fontWeight: FontWeight.w800, color: Colors.white))),
            const Spacer(),
            if (big) Text(content.big, style: ts.copyWith(fontSize: 340, fontWeight: FontWeight.w900, color: style.accent, height: 1)),
            if (content.title.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 30), child: Text(content.title, style: ts.copyWith(fontSize: big ? 64 : 76, fontWeight: FontWeight.w800))),
            Text(
              k == StoryKind.quote ? '“${content.body}”' : content.body,
              maxLines: 12,
              overflow: TextOverflow.ellipsis,
              style: ts.copyWith(fontSize: k == StoryKind.formula ? 84 : big ? 54 : 62, fontStyle: k == StoryKind.quote ? FontStyle.italic : FontStyle.normal, fontFamily: k == StoryKind.formula ? 'Courier' : style.family),
            ),
            if (content.detail.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 40), child: Text(content.detail, style: ts.copyWith(fontSize: 44, color: style.accent, fontWeight: FontWeight.w700))),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (style.name.isNotEmpty) Text(style.name, style: ts.copyWith(fontSize: 50, fontWeight: FontWeight.w800)),
                  Text(style.brand, style: ts.copyWith(fontSize: 40, color: t.fg.withValues(alpha: .7))),
                ]),
              ),
              if (style.link.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  color: Colors.white,
                  child: QrImageView(data: style.link, size: 220, padding: EdgeInsets.zero, backgroundColor: Colors.white),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Draws the card at 1080 x 1920 and returns PNG bytes. No server involved.
Future<Uint8List> renderStoryPng(GlobalKey key) async {
  final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final img = await b.toImage(pixelRatio: 1080 / b.size.width);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Uint8List _jpg(Uint8List png) => Uint8List.fromList(img.encodeJpg(img.decodePng(png)!, quality: 90));

/// The same card as a JPEG, for apps that do not take PNG.
Future<Uint8List> pngToJpg(Uint8List png) => compute(_jpg, png);

/// Pick a look, edit the words, then share or save the card.
class StoryScreen extends StatefulWidget {
  const StoryScreen(this.s, this.content, {super.key});
  final Store s;
  final StoryContent content;
  @override
  State<StoryScreen> createState() => _StoryScreenState();
}

class _StoryScreenState extends State<StoryScreen> {
  final boundary = GlobalKey();
  late StoryStyle style = StoryStyle(name: widget.s.profileName);
  late final title = TextEditingController(text: widget.content.title);
  late final body = TextEditingController(text: widget.content.body);
  final name = TextEditingController();
  final link = TextEditingController();
  bool busy = false;
  bool asJpg = false;

  @override
  void initState() {
    super.initState();
    name.text = style.name;
  }

  StoryContent get live => StoryContent(widget.content.kind, title.text, body.text, detail: widget.content.detail, big: widget.content.big);

  Future<void> _share() async {
    setState(() => busy = true);
    try {
      var bytes = await renderStoryPng(boundary);
      if (asJpg) bytes = await pngToJpg(bytes);
      await widget.s.setProfileName(name.text);
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: asJpg ? 'image/jpeg' : 'image/png', name: asJpg ? 'wrenote-story.jpg' : 'wrenote-story.png')], text: 'Made with Wrenote'));
    } catch (_) {
      if (mounted) toast(context, 'Could not share the picture on this device.', error: true);
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(backgroundColor: C.bg, elevation: 0, foregroundColor: C.ink, title: const Text('Story card')),
      body: LayoutBuilder(builder: (c, box) {
        final wide = box.maxWidth > 760;
        final preview = Center(
          child: AspectRatio(
            aspectRatio: 9 / 16,
            child: RepaintBoundary(key: boundary, child: FittedBox(child: StoryCardView(live, style))),
          ),
        );
        final controls = ListView(padding: const EdgeInsets.all(20), children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Heading'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 10),
          TextField(controller: body, maxLines: 4, decoration: const InputDecoration(labelText: 'Text'), onChanged: (_) => setState(() {})),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < storyTemplates.length; i++) ChoiceChip(label: Text(storyTemplates[i].name), selected: style.template == i, onSelected: (_) => setState(() => style.template = i)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in storyFonts.keys) ChoiceChip(label: Text(f), selected: style.font == f, onSelected: (_) => setState(() => style.font = f)),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final col in const [null, Color(0xFFC87D55), Color(0xFF3D7953), Color(0xFF2F5DA8), Color(0xFFB0306A)])
              GestureDetector(
                onTap: () => setState(() => style.accentOverride = col),
                child: Container(width: 34, height: 34, decoration: BoxDecoration(color: col ?? style.t.accent, shape: BoxShape.circle, border: Border.all(color: style.accentOverride == col ? C.ink : C.line, width: 2)), child: col == null ? const Icon(Icons.auto_awesome, size: 16) : null),
              ),
          ]),
          const SizedBox(height: 14),
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Your name on the card'), onChanged: (v) => setState(() => style.name = v.trim())),
          const SizedBox(height: 10),
          TextField(controller: link, decoration: const InputDecoration(labelText: 'Link for a QR code (optional)', hintText: 'Paste a share code or web address'), onChanged: (v) => setState(() => style.link = v.trim())),
          const SizedBox(height: 18),
          Wrap(spacing: 8, children: [for (final f in const ['PNG', 'JPG']) ChoiceChip(label: Text(f), selected: asJpg == (f == 'JPG'), onSelected: (_) => setState(() => asJpg = f == 'JPG'))]),
          const SizedBox(height: 10),
          NbBtn('Share or save picture', busy: busy, onTap: busy ? null : _share),
          const SizedBox(height: 6),
          const Text('Exports a 1080 × 1920 picture, made on this device.', style: TextStyle(color: C.mute, fontSize: 12)),
        ]);
        return wide
            ? Row(children: [Expanded(child: Padding(padding: const EdgeInsets.all(20), child: preview)), SizedBox(width: 380, child: controls)])
            : Column(children: [Expanded(flex: 5, child: Padding(padding: const EdgeInsets.all(12), child: preview)), Expanded(flex: 5, child: controls)]);
      }),
    );
  }
}
