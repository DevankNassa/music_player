import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insta_playlist/services/json_file.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  const json = JsonFile('tags.json');
  File file([String ending = '']) => File(p.join(root.path, 'tags.json$ending'));

  setUp(() {
    root = Directory.systemTemp.createTempSync('json_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => root.path,
    );
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('overlapping writes never garble the file, and the last one wins', () async {
    final padding = 'x' * 100000;
    await Future.wait([
      for (var i = 0; i < 40; i++) json.write({'n': i, 'pad': padding.substring(i * 1000)}),
    ]);
    expect((jsonDecode(file().readAsStringSync()) as Map)['n'], 39);
    expect((await json.read() as Map)['n'], 39);
  });

  test('a write stores the value as it was when it was asked for', () async {
    final tags = ['a'];
    final write = json.write(tags);
    tags.add('b');
    await write;
    expect(await json.read(), ['a']);
  });

  test('a damaged file is set aside and the version before it used', () async {
    await json.write(['one']);
    await json.write(['one', 'two']);
    file().writeAsStringSync('["one", "tw');
    expect(await json.read(), ['one']);
    expect(file('.damaged').readAsStringSync(), '["one", "tw');

    await json.write(['three']);
    expect(await json.read(), ['three']);
    expect(file('.damaged').existsSync(), isTrue);
  });

  test('nothing there reads as null', () async {
    expect(await json.read(), isNull);
    file().writeAsStringSync('nonsense');
    expect(await json.read(), isNull);
  });
}
