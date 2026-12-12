import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:learnloop/src/auth.dart';
import 'package:learnloop/src/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Box<String> box;
  late Directory dir;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ll');
    Hive.init(dir.path);
    box = await Hive.openBox<String>('t');
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async { await Hive.close(); dir.deleteSync(recursive: true); });

  test('accounts: sign up, wrong password, sign in, duplicate', () async {
    final a = Auth(box);
    final u = await a.signUp('Ada', 'Ada@x.io', 'password1');
    expect(a.current?.id, u.id);
    await a.signOut();
    expect(a.current, isNull);
    expect(() => a.signIn('ada@x.io', 'nope'), throwsA(isA<String>()));
    expect((await a.signIn('ADA@x.io', 'password1')).id, u.id);
    expect(() => a.signUp('', 'ada@x.io', 'password1'), throwsA(isA<String>()));
    expect(() => a.signUp('', 'bad', 'password1'), throwsA(isA<String>()));
    expect(box.get('users'), isNot(contains('password1')));
  });

  test('notebooks persist per account and stay separate', () async {
    final p = await SharedPreferences.getInstance();
    final s = Store(p, box, 'u1')..add('Chain rule', 'Calculus');
    await s.flush();
    expect(Store(p, box, 'u1').notebooks.single.title, 'Chain rule');
    expect(Store(p, box, 'u2').notebooks, isEmpty);
  });
}
