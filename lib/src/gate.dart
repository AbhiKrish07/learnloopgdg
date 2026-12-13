import 'package:flutter/material.dart';
import 'services.dart';
import 'store.dart';
import 'theme.dart';

/// Every AI call passes here: needs a key, and the user's say-so to send notes to the provider.
Future<bool> aiReady(BuildContext context, Store store, {bool ask = true}) async {
  if (!store.cfg.ready) {
    if (ask) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Groq key missing', style: serif(24)),
          content: const Text('Start the app with your key in the environment: put GROQ_API_KEY in .env and run ./run.sh.'),
          actions: [NbBtn('OK', small: true, onTap: () => Navigator.pop(ctx))],
        ),
      );
    }
    return false;
  }
  if (store.consent) return true;
  if (!ask) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Let LearnLoop read your work?', style: serif(24)),
      content: Text('To check your notes, answer questions and build study material, the text of your pages and sources, and images of your handwriting, are sent to Groq. '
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
