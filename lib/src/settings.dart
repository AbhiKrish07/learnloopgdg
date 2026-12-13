import 'package:flutter/material.dart';
import 'models.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen(this.store, {super.key, this.first = false, this.embedded = false, this.onSignOut});
  final Store store;
  final bool first, embedded;
  final VoidCallback? onSignOut;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String provider = widget.store.cfg.provider;
  late final key = TextEditingController(text: widget.store.cfg.key);
  late final model = TextEditingController(text: widget.store.cfg.model);
  late final url = TextEditingController(text: widget.store.cfg.baseUrl);
  bool hide = true, testing = false, ok = false;
  String? result;
  Store get s => widget.store;

  AiConfig get cfg => AiConfig(provider: provider, key: key.text, model: model.text, baseUrl: url.text, visionModel: s.cfg.visionModel);

  Future<void> _test() async {
    setState(() { testing = true; result = null; });
    try {
      await Ai(cfg).json('Reply with {"ok":true}.', 'ping');
      ok = true;
      result = 'Connected. ${cfg.modelName} answered.';
    } on AiException catch (e) {
      ok = false;
      result = e.message;
    }
    if (mounted) setState(() => testing = false);
  }

  Future<void> _save() async {
    await s.saveConfig(cfg);
    if (!mounted) return;
    if (widget.embedded) { toast(context, 'Saved'); } else { Navigator.pop(context, true); }
  }

  Widget _toggle(String title, String sub, bool v, ValueChanged<bool> f) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)), Text(sub, style: const TextStyle(color: C.mute, fontSize: 13, height: 1.4))])),
          NbSwitch(v, f),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final preset = AiConfig.presets[provider]!;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: widget.first || widget.embedded ? null : AppBar(backgroundColor: C.bg, elevation: 0, title: Text('Settings', style: serif(26))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Centered(
            max: 620,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (widget.first) ...[
                const SizedBox(height: 16),
                Text('LearnLoop', style: h1(32)),
                const SizedBox(height: 22),
                Text('Connect your AI', style: serif(40, h: 1.1)),
                const SizedBox(height: 10),
                const Text('LearnLoop runs on your own API key. It is saved on this device only and sent only to the provider you pick.', style: TextStyle(color: C.mute, fontSize: 16, height: 1.5)),
                const SizedBox(height: 24),
              ],
              NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Lb('Provider'),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final p in AiConfig.presets.keys) NbChip(p, on: provider == p, onTap: () => setState(() { provider = p; result = null; }))]),
                const SizedBox(height: 18),
                const Lb('API key'),
                const SizedBox(height: 8),
                NbField(controller: key, obscure: hide, hint: provider == 'Groq' ? 'gsk_…' : 'sk-…', onChanged: (_) => setState(() => result = null),
                    suffix: IconButton(icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: C.mute), onPressed: () => setState(() => hide = !hide))),
                const SizedBox(height: 18),
                const Lb('Model'),
                const SizedBox(height: 8),
                NbField(controller: model, hint: preset[1].isEmpty ? 'model name' : preset[1]),
                if (provider == 'Custom') ...[
                  const SizedBox(height: 18),
                  const Lb('Base URL (OpenAI-compatible)'),
                  const SizedBox(height: 8),
                  NbField(controller: url, hint: 'https://…/v1'),
                ],
                const SizedBox(height: 18),
                if (result != null) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(result!, style: TextStyle(color: ok ? C.green : C.bad, fontWeight: FontWeight.w600, height: 1.4))),
                Wrap(spacing: 12, runSpacing: 10, children: [
                  NbBtn('Test connection', primary: false, busy: testing, onTap: key.text.trim().isEmpty ? null : _test),
                  NbBtn(widget.first ? 'Continue' : 'Save', onTap: _save),
                  if (widget.first) NbBtn('Skip for now', primary: false, onTap: () async { await s.markSetupSeen(); if (context.mounted) Navigator.pop(context, true); }),
                ]),
              ])),
              if (!widget.first) ...[
                const SizedBox(height: 22),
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
                    'Sources': 'Reads imported papers when you ask a question.',
                  }[a]!, s.agents[a]!, (v) async { await s.setPref('agent_$a', v); setState(() {}); }),
                ])),
                const SizedBox(height: 22),
                NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Lb('Writing'),
                  _toggle('Palm rejection', 'Ignore finger touches while drawing so only a stylus or mouse writes.', s.palm, (v) async { await s.setPref('palm', v); setState(() {}); }),
                  _toggle('Allow AI to read my work', 'May send notes, sources, notebook memory, questions, recent chat and handwriting images to ${s.cfg.provider} when you use AI features.', s.consent, (v) async { await s.setPref('consent', v); setState(() {}); }),
                ])),
                const SizedBox(height: 22),
                NbBtn('Delete all notebooks on this device', primary: false, onTap: () async {
                  final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Delete everything?'), content: const Text('This removes every notebook, source and progress record from this device. It cannot be undone.'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete'))]));
                  if (yes == true) { await s.wipe(); if (context.mounted) toast(context, 'Everything deleted'); }
                }),
              ],
              if (widget.onSignOut != null) ...[const SizedBox(height: 14), NbBtn('Sign out', primary: false, onTap: widget.onSignOut)],
              const SizedBox(height: 22),
              const Text('You can edit notebook memory and clear chat in Studio. Changes affect future requests. They cannot recall data already sent to a provider.', style: TextStyle(color: C.mute, fontSize: 13, height: 1.5)),
            ]),
          ),
        ),
      ),
    );
  }
}
