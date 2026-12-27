@Tags(['process'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dart_mutant/src/flutter_batch.dart';
import 'package:test/test.dart';

import '../support/package_fixture.dart';

/// The report of one start of the test runner can be longer than the
/// memory there is: a start has 190 wrappers, and the tests of one have
/// printed 4.9 GB. Reading such a report as one text ended a run of 8
/// hours with "Out of Memory".
void main() {
  late PackageFixture package;

  setUp(() => package = PackageFixture());

  tearDown(() => package.delete());

  test('a report of 360 MB is read with 256 MB of memory', () {
    const wrappers = 30;
    const megabyte = 1024 * 1024;
    final file = package.file('report.json').openSync(mode: FileMode.write);
    var id = 0;
    var time = 0;
    void add(Map<String, Object?> event, String type) => file.writeStringSync(
      '${jsonEncode({...event, 'type': type, 'time': time += 10})}\n',
    );
    void test(int suite, String name, {String? prints}) {
      final test = id++;
      add({
        'test': {
          'id': test,
          'name': name,
          'suiteID': suite,
          'groupIDs': [1],
        },
      }, 'testStart');
      if (prints != null) {
        // Less than is kept of a wrapper (16 MB), so that it stays clear.
        for (var i = 0; i < 12; i++) {
          add({
            'testID': test,
            'messageType': 'print',
            'message': prints,
          }, 'print');
        }
      }
      add({'testID': test, 'result': 'success'}, 'testDone');
    }

    final megabyteOfText = 'x' * megabyte;
    for (var position = 0; position < wrappers; position++) {
      final suite = id++;
      add({
        'suite': {
          'id': suite,
          'platform': 'vm',
          'path': '/copy/${wrapperPathOf(position)}',
        },
      }, 'suite');
      test(suite, '(setUpAll)');
      test(suite, 'first', prints: megabyteOfText);
      test(suite, '(tearDownAll)');
    }
    add({'success': true}, 'done');
    file.closeSync();
    expect(
      package.file('report.json').lengthSync(),
      greaterThan(360 * megabyte),
    );

    final result = Process.runSync(Platform.resolvedExecutable, [
      '--old_gen_heap_size=256',
      'test/support/suites_in.dart',
      package.file('report.json').path,
    ]);
    expect(result.stderr, isEmpty);
    expect(result.exitCode, 0);
    expect(result.stdout, '$wrappers $wrappers true\n');
  });
}
