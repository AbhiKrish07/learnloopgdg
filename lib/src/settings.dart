import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'errors.dart';
import 'legal.dart';
import 'services.dart';
import 'store.dart';
import 'buddy.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(this.store, {super.key, this.embedded = false, this.onSignOut});
  final Store store;
  final bool embedded;
  final VoidCallback? onSignOut;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final key = TextEditingController(text: widget.store.cfg.key);
  late final _localUrl = TextEditingController(text: Ai.localUrl), _localModel = TextEditingController(text: Ai.localModel);
  bool testing = false, ok = false, hide = true;
  String? result;
  Store get s => widget.store;

  Future<void> _test() async {
    setState(() { testing = true; result = null; });
    try {
      await s.saveKey(key.text);
      await Ai(s.cfg).json('Reply with {"ok":true}.', 'ping');
      ok = true;
      result = 'Connected to Google Gemini.';
    } on AiException catch (e) {
      ok = false;
      result = e.message;
    }
    if (mounted) setState(() => testing = false);
  }

  Widget _toggle(String title, String sub, bool v, ValueChanged<bool> f) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)), Text(sub, style: const TextStyle(color: C.mute, fontSize: 13, height: 1.4))])),
          NbSwitch(v, f),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Centered(
              max: 620,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Settings', style: h1(38)),
                const SizedBox(height: 20),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (s.cloud) ...[
                    const Lb('AI'),
                    const SizedBox(height: 8),
                    const Text('AI features run through Wrenote\'s server. You do not need an API key.', style: TextStyle(height: 1.4)),
                    const SizedBox(height: 16),
                    const Lb('Sync'),
                    const SizedBox(height: 6),
                    Text(s.syncStatus.isEmpty ? 'Not synced yet' : s.syncStatus, style: const TextStyle(color: C.mute)),
                    const SizedBox(height: 10),
                    NbBtn('Sync now', primary: false, small: true, onTap: () async { await s.flush(); await s.sync(); }),
                  ] else ...[
                  const Lb('Provider'),
                  const SizedBox(height: 8),
                  const Wrap(children: [NbChip('Google Gemini', on: true)]),
                  const SizedBox(height: 16),
                  const Lb('Model'),
                  const SizedBox(height: 6),
                  const Text('Chosen automatically from the models your key can use', style: const TextStyle(color: C.mute)),
                  const SizedBox(height: 16),
                  const Lb('Gemini API key'),
                  const SizedBox(height: 8),
                  NbField(controller: key, obscure: hide, hint: 'AIza…', onChanged: (_) => setState(() => result = null),
                      suffix: IconButton(icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: C.mute), onPressed: () => setState(() => hide = !hide))),
                  if (result != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(result!, style: TextStyle(color: ok ? C.green : C.bad, fontWeight: FontWeight.w600, height: 1.4))),
                  const SizedBox(height: 14),
                  Wrap(spacing: 12, runSpacing: 10, children: [
                    NbBtn('Save and test', busy: testing, onTap: key.text.trim().isEmpty ? null : _test),
                    NbBtn('Save only', primary: false, onTap: () async { await s.saveKey(key.text); if (mounted) toast(context, 'Key saved on this device'); }),
                  ]),
                  ],
                ])),
                const SizedBox(height: 18),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('Your study buddy'),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<Pet>(valueListenable: petChoice, builder: (_, cur, __) => Wrap(spacing: 14, runSpacing: 14, children: [
                    for (final p in Pet.values) GestureDetector(
                      onTap: () => setPet(widget.store.prefs, p),
                      child: Container(width: 96, padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: cur == p ? C.accent : C.panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: cur == p ? C.blue : C.line, width: cur == p ? 2 : 1)), child: Column(children: [
                        _PetPreview(p), const SizedBox(height: 4), Text(petName(p), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      ])),
                    ),
                  ])),
                ])),
                const SizedBox(height: 18),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('Proactive AI'),
                  const SizedBox(height: 10),
                  const Text('How soon after you stop writing the Spotter checks the page.', style: TextStyle(color: C.mute, height: 1.4)),
                  const SizedBox(height: 10),
                  Seg<int>(options: const {0: 'Quiet', 1: 'Normal', 2: 'Eager'}, value: s.nudge, onChanged: (v) async { await s.setPref('nudge', v); setState(() {}); }),
                  const SizedBox(height: 14),
                  for (final a in Store.agentNames) _toggle(a, const {
                    'Spotter': 'Flags slips in your maths, logic and facts.',
                    'Coach': 'The floating helper that surfaces what it noticed.',
                    'Visualizer': 'Turns ideas into small interactive plots.',
                    'Wonder': 'Asks open questions about selected text.',
                    'Recall': 'Quizzes you from your own pages.',
                    'Sources': 'Reads your PDFs when you ask a question.',
                  }[a]!, s.agents[a]!, (v) async { await s.setPref('agent_$a', v); setState(() {}); }),
                ])),
                const SizedBox(height: 18),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('Writing and privacy'),
                  _toggle('Palm rejection', 'Ignore finger touches while drawing so only a stylus or mouse writes.', s.palm, (v) async { await s.setPref('palm', v); setState(() {}); }),
                  if (s.cloud) _toggle('Send crash reports', 'Sends an error message and a few lines of technical detail, with your app version and device type, when the app breaks. Never your notes, PDFs, keys or email.', s.reports, (v) async { await s.setPref('reports', v); setState(() {}); }),
                  _toggle('Allow AI to read my work', 'Sends page text, PDF passages and handwriting images to Google Gemini when you use AI features.', s.consent, (v) async { await s.setPref('consent', v); setState(() {}); }),
                ])),
                const SizedBox(height: 18),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('AI usage'),
                  const SizedBox(height: 8),
                  Text('${s.callsToday} of ${s.dailyCap} AI requests used today', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('The page checker only runs after a real pause on new writing, at most every 25 seconds and 8 times per page, and uses the lighter model. This daily limit covers everything.', style: TextStyle(color: C.mute, fontSize: 13, height: 1.4)),
                  const SizedBox(height: 12),
                  Seg<int>(options: const {50: '50', 150: '150', 400: '400'}, value: s.dailyCap, onChanged: (v) async { await s.setCap(v); setState(() {}); }),
                ])),
                const SizedBox(height: 18),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('Local model (backup)'),
                  const SizedBox(height: 8),
                  const Text('Optional. If the online AI cannot be reached, Wrenote tries a model running on your own computer, such as Ollama or LM Studio. Text only: handwriting images still need the online AI. Your notes go to that address, so only use one you trust.', style: TextStyle(color: C.mute, height: 1.4)),
                  const SizedBox(height: 10),
                  TextField(controller: _localUrl, decoration: const InputDecoration(labelText: 'Address', hintText: 'http://localhost:11434/v1')),
                  const SizedBox(height: 8),
                  TextField(controller: _localModel, decoration: const InputDecoration(labelText: 'Model name', hintText: 'llama3.1')),
                  const SizedBox(height: 10),
                  NbBtn('Save', small: true, primary: false, onTap: () async { await s.setLocalModel(_localUrl.text, _localModel.text); if (mounted) toast(context, _localUrl.text.trim().isEmpty ? 'Local model turned off' : 'Local model saved'); }),
                ])),
                const SizedBox(height: 18),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('Help and diagnostics'),
                  const SizedBox(height: 8),
                  Text('${ErrorLog.entries.length} recorded errors on this device. Reports contain no notes, PDFs or keys.', style: const TextStyle(color: C.mute, height: 1.4)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 10, children: [
                    NbBtn('Privacy and terms', primary: false, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen()))),
                    NbBtn('Copy report', primary: false, onTap: () { Clipboard.setData(ClipboardData(text: ErrorLog.report(app: 'beta', notebooks: s.notebooks.length, callsToday: s.callsToday))); toast(context, 'Report copied'); }),
                    NbBtn('Clear errors', primary: false, onTap: () async { await ErrorLog.clear(); setState(() {}); }),
                  ]),
                ])),
                const SizedBox(height: 18),
                Wrap(spacing: 12, runSpacing: 10, children: [
                  if (widget.onSignOut != null) NbBtn('Sign out', primary: false, onTap: widget.onSignOut),
                  NbBtn('Delete all notebooks', primary: false, onTap: () async {
                    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Delete everything?'), content: const Text('This removes every notebook and progress record from this device. It cannot be undone.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
                    if (yes == true) { await s.wipe(); if (mounted) toast(context, 'Everything deleted'); }
                  }),
                ]),
              ]),
            ),
          ),
        ),
      );
}


/// Shows one pet regardless of the current choice.
class _PetPreview extends StatelessWidget {
  const _PetPreview(this.pet);
  final Pet pet;
  @override
  Widget build(BuildContext context) => SizedBox(width: 64, height: 64, child: CustomPaint(painter: pet == Pet.loop ? BuddyPainter(Mood.happy, const Color(0xFFF08A5D), 0, false) : SimplePetPainter(pet, Mood.idle, 0, false)));
}
