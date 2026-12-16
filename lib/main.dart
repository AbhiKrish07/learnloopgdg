import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'src/auth.dart';
import 'src/errors.dart';
import 'src/legal.dart';
import 'src/home.dart';
import 'src/signin.dart';
import 'src/store.dart';
import 'src/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  final box = await Hive.openBox<String>('learnloop');
  ErrorLog.init(box);
  final prefs = await SharedPreferences.getInstance();
  runZonedGuarded(() => runApp(LearnLoopApp(prefs, box)), (e, st) => ErrorLog.record('zone', '$e', st));
}

class LearnLoopApp extends StatefulWidget {
  const LearnLoopApp(this.prefs, this.box, {super.key});
  final SharedPreferences prefs;
  final Box<String> box;
  @override
  State<LearnLoopApp> createState() => _LearnLoopAppState();
}

class _LearnLoopAppState extends State<LearnLoopApp> {
  late final auth = Auth(widget.box);
  Store? store;

  @override
  void initState() {
    super.initState();
    final a = auth.current;
    if (a != null) store = Store(widget.prefs, widget.box, a.id);
  }

  void _in(Account a) => setState(() => store = Store(widget.prefs, widget.box, a.id));

  Future<void> _out() async {
    await store?.flush();
    await auth.signOut();
    setState(() => store = null);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'LearnLoop',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: store == null ? SignIn(auth, _in) : !store!.onboarded ? Welcome(onDone: (ai) async { await store!.setPref('consent', ai); await store!.setPref('onboarded', true); setState(() {}); }) : HomeScreen(store!, account: auth.current!, onSignOut: _out, key: ValueKey(store!.userId)),
      );
}
