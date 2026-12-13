import 'package:flutter/material.dart';
import 'services.dart';
import 'settings.dart';
import 'store.dart';
import 'theme.dart';

/// Every AI call passes here: needs a key, and the user's say-so to send notes to the provider.
Future<bool> aiReady(BuildContext context, Store store, {bool ask = true}) async {
  if (!store.cfg.ready) {
    if (!ask) return false;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add an API key first', style: serif(24)),
        content: const Text('This feature needs an AI provider. Your key stays on this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          NbBtn('Open settings', small: true, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    if (go == true && context.mounted) await Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(store)));
    return store.cfg.ready && store.consent;
  }
  if (store.consent) return true;
  if (!ask) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Let LearnLoop read your work?', style: serif(24)),
      content: Text('To check your notes, answer questions and build study material, your notes, sources, notebook memory, questions, recent chat and handwriting images may be sent to ${store.cfg.provider}. '
          'Do not allow this for confidential or unpublished work. You can turn it off in Settings.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
        NbBtn('Allow', small: true, onTap: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  if (ok == true) await store.setPref('consent', true);
  return ok == true;
}

/// Runs [job] with a friendly error toast.
Future<T?> guarded<T>(BuildContext context, Future<T> Function() job) async {
  try {
    return await job();
  } on AiException catch (e) {
    if (context.mounted) toast(context, e.message);
  } catch (e) {
    if (context.mounted) toast(context, 'Something went wrong. Try again.');
  }
  return null;
}
