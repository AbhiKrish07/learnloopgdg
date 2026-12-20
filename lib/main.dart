import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'src/buddy.dart';
import 'src/auth.dart';
import 'src/cloud.dart';
import 'src/models.dart';
import 'src/errors.dart';
import 'src/reporting.dart';
import 'src/audio.dart';
import 'src/legal.dart';
import 'src/home.dart';
import 'src/signin.dart';
import 'src/store.dart';
import 'src/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final box = await Hive.openBox<String>('learnloop');
  await AudioStore.init();
  ErrorLog.init(box);
  final prefs = await SharedPreferences.getInstance();
  loadPet(prefs);
  if (!localOnly) await initCloud();
  runZonedGuarded(() => runApp(LearnLoopApp(prefs, box)), (e, st) => ErrorLog.record('zone', '$e', st));
}

class LearnLoopApp extends StatefulWidget {
  const LearnLoopApp(this.prefs, this.box, {super.key, this.local = localOnly});
  /// Local-only mode: accounts and notebooks stay on this device, nothing goes online. Tests set it to run the app offline.
  final bool local;
  final SharedPreferences prefs;
  final Box<String> box;
  @override
  State<LearnLoopApp> createState() => _LearnLoopAppState();
}

class _LearnLoopAppState extends State<LearnLoopApp> {
  late final AuthApi auth = widget.local ? Auth(widget.box) : CloudAuth();
  Store? store;
  final nav = GlobalKey<NavigatorState>();
  late final ErrorReporter reporter = ErrorReporter(sink: sendErrorReports, enabled: () => store?.reports ?? true, signedIn: () => !widget.local && auth.current != null);
  StreamSubscription<void>? _recovery;

  @override
  void dispose() { _recovery?.cancel(); reporter.dispose(); ErrorLog.onRecorded = null; super.dispose(); }

  @override
  void initState() {
    super.initState();
    ErrorLog.onRecorded = reporter.schedule;
    reporter.schedule(const Duration(seconds: 20)); // errors left over from an earlier run
    // Opening the reset link in the email signs the person in; make them choose a new password before anything else.
    _recovery = auth.recovery.listen((_) {
      nav.currentState?.push(MaterialPageRoute<void>(builder: (_) => NewPassword(auth, (a) { if (store == null) _in(a); })));
    });
    final a = auth.current;
    AiConfig.cloudReady = () => !widget.local && auth.current != null;
    if (a != null) store = _make(a);
  }

  Store _make(Account a) {
    final s = Store(widget.prefs, widget.box, a.id, cloud: !widget.local);
    s.sync();
    reporter.schedule(const Duration(seconds: 20));
    return s;
  }

  void _in(Account a) => setState(() => store = _make(a));

  Future<void> _out() async {
    await store?.flush();
    await auth.signOut();
    setState(() => store = null);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'LearnLoop',
        navigatorKey: nav,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: store == null ? SignIn(auth, _in) : !store!.onboarded ? Welcome(onDone: (ai) async { await store!.setPref('consent', ai); await store!.setPref('onboarded', true); setState(() {}); }) : HomeScreen(store!, account: auth.current!, onSignOut: _out, key: ValueKey(store!.userId)),
      );
}
