@Tags(['process'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:dart_mutant/dart_mutant.dart';
import 'package:test/test.dart';

import '../support/package_fixture.dart';

// On line 2 the tests kill every mutant, on line 5 `y * 2` lets some
// through, and lines 1, 3, 4 and 6 have only what spans them.
const source = '''
int f(int x, int y) {
  if (x > y) {
    return x - y;
  }
  return x + y * 2;
}

/// A comment.
int g(int x) => x - 1;
''';
const rules = ['expect: x > y', 'expect: x - y', 'expect: x + y'];

typedef Json = Map<String, Object?>;

/// `"lines"` in a plan: a run that is limited to some lines of a file.
void main() {
  late PackageFixture package;

  setUp(() {
    package = PackageFixture();
    package.write('lib/a.dart', source);
    package.fakeTest('lib/a.dart', rules);
  });

  tearDown(() => package.delete());

  String at(String name) => '${package.path}/$name';

  /// Runs `lib/a.dart`, limited to [lines] (`null`: the whole file).
  Future<int> mutate(
    List<List<int>>? lines, {
    List<String> arguments = const [],
    bool force = false,
    int jobs = 1,
  }) {
    package.out.clear();
    package.err.clear();
    package.write(
      'plan.json',
      jsonEncode({
        'version': 1,
        'targets': [
          {
            'file': 'lib/a.dart',
            'tests': ['lib/a_test.dart'],
            'lines': ?lines,
          },
        ],
      }),
    );
    return run([
      'run',
      '--dir',
      package.path,
      '--jobs',
      '$jobs',
      if (force) '--force',
      '--plan',
      at('plan.json'),
      '--report',
      at('report.json'),
      ...arguments,
      '--',
      ...package.fake,
    ], package.io);
  }

  Json report([String name = 'report.json']) =>
      jsonDecode(package.read(name)) as Json;

  List<Json> mutants([String name = 'report.json']) =>
      (((report(name)['files']! as Json)['lib/a.dart']! as Json)['mutants']!
              as List)
          .cast<Json>();

  List<Object?> statuses([String name = 'report.json']) => [
    for (final mutant in mutants(name)) mutant['status'],
  ];

  int lineOf(Json mutant, String end) =>
      ((mutant['location']! as Json)[end]! as Json)['line']! as int;

  /// What [whole] says of the mutants on lines [first] to [last], and
  /// `Pending` for the others.
  List<Object?> only(List<Json> whole, int first, int last) => [
    for (final mutant in whole)
      lineOf(mutant, 'start') <= last && lineOf(mutant, 'end') >= first
          ? mutant['status']
          : 'Pending',
  ];

  for (final jobs in [1, 2]) {
    test('with --jobs $jobs the mutants on the lines have the status a run of '
        'the whole file gives them, and the others are Pending', () async {
      expect(await mutate(null, force: true, jobs: jobs), 1);
      final whole = mutants();
      expect(statuses(), containsAll(['Killed', 'Survived']));
      for (final (first, last) in [(2, 2), (3, 3), (5, 5), (1, 9)]) {
        await mutate(
          [
            [first, last],
          ],
          force: true,
          jobs: jobs,
        );
        final expected = only(whole, first, last);
        expect(statuses(), expected, reason: '$first-$last');
        expect(
          [for (final mutant in mutants()) mutant['id']],
          [for (final mutant in whole) mutant['id']],
        );
        expect(report()['config'], {
          'mutatorsVersion': 2,
          'lines': {
            'lib/a.dart': [
              [first, last],
            ],
          },
        });
      }
    });
  }

  test('only the mutants on the lines are run, once each', () async {
    await mutate(null);
    final own = only(
      mutants(),
      2,
      2,
    ).where((status) => status == 'Killed' || status == 'Survived').length;
    File(at('runs.log')).deleteSync();
    await mutate([
      [2, 2],
    ], force: true);
    // And one run without a mutant.
    expect(package.runs, hasLength(own + 1));
    final all = mutants().length;
    expect(package.out.last, contains('$own of $all mutants / '));
  });

  test('a survivor on none of the lines does not fail the run, and one on '
      'them does', () async {
    expect(
      await mutate([
        [2, 2],
      ]),
      0,
    );
    expect(package.err, isEmpty);
    expect(
      await mutate([
        [5, 5],
      ]),
      1,
    );
    expect(package.err, contains(startsWith('  - lib/a.dart:5:')));
  });

  group('no mutant on the lines', () {
    for (final lines in [
      [
        [8, 8],
      ],
      <List<int>>[],
    ]) {
      test('$lines: the tests are run once without a mutant, and the file is '
          'in the report', () async {
        expect(await mutate(lines), 0);
        expect(package.runs, hasLength(1));
        expect(package.err, isEmpty);
        expect(statuses().toSet(), {'Pending'});
      });

      test('$lines: tests that fail without a mutant fail the file', () async {
        package.fakeTest('lib/a.dart', ['expect: not in the file']);
        expect(await mutate(lines), 1);
        expect(report()['files'], isEmpty);
        expect(
          package.err,
          containsAllInOrder([
            'dart_mutant run: 1 file(s) could not be mutation tested',
            startsWith('  - lib/a.dart: the tests fail without a mutant'),
          ]),
        );
        // And nothing is kept that lets the next run pass.
        expect(await mutate(lines), 1);
        expect(report()['files'], isEmpty);
      });
    }

    test('results on other lines do not stand for the tests: they are run '
        'again', () async {
      expect(
        await mutate([
          [2, 2],
        ]),
        0,
      );
      final runs = package.runs.length;
      expect(
        await mutate([
          [8, 8],
        ]),
        0,
      );
      expect(package.runs, hasLength(runs + 1));
    });

    test(
      'a cached result on the lines is enough, as for a whole file',
      () async {
        await mutate([
          [2, 2],
        ]);
        final runs = package.runs.length;
        await mutate([
          [2, 2],
        ]);
        expect(package.runs, hasLength(runs));
      },
    );

    test('a file that is not there still fails', () async {
      package.file('lib/a.dart').deleteSync();
      expect(await mutate([]), 1);
      expect(package.err, contains(startsWith('  - lib/a.dart: file not')));
    });
  });

  group('results of the last run', () {
    test('a later run tests the mutants that were left out, and no '
        'others', () async {
      expect(await mutate(null, force: true), 1);
      final whole = statuses();
      final runsOfWhole = package.runs.length;
      File(at('runs.log')).deleteSync();
      await mutate([
        [2, 2],
      ], force: true);
      expect(await mutate(null), 1);
      expect(statuses(), whole);
      expect(report()['config'], {'mutatorsVersion': 2});
      // Each mutant once, and a run without a mutant in each of the two.
      expect(package.runs, hasLength(runsOfWhole + 1));
    });

    test('a limited run takes its results from a run of the whole file, and '
        'loses none of the others', () async {
      await mutate(null);
      final whole = mutants();
      final runs = package.runs.length;
      expect(
        await mutate([
          [2, 2],
        ]),
        0,
      );
      expect(statuses(), only(whole, 2, 2));
      expect(await mutate(null), 1);
      expect(statuses(), [for (final mutant in whole) mutant['status']]);
      expect(package.runs, hasLength(runs));
    });
  });

  test('a mutant that did not end in an earlier run stays one of those, when '
      'a run leaves it out', () async {
    await mutate(null);
    const path = '.dart_tool/dart_mutant/incremental.json';
    final saved = jsonDecode(package.read(path)) as Json;
    List<Json> kept(Json saved) =>
        (((saved['files']! as Json)['lib/a.dart']! as Json)['mutants']! as List)
            .cast<Json>();
    final index = mutants().indexWhere(
      (mutant) => lineOf(mutant, 'start') == 5 && mutant['status'] == 'Killed',
    );
    kept(saved)[index]['status'] = 'Timeout';
    package.write(path, jsonEncode(saved));
    await mutate([
      [2, 2],
    ]);
    expect(statuses()[index], 'Pending');
    expect(
      kept(jsonDecode(package.read(path)) as Json)[index]['status'],
      'Timeout',
    );
  });

  test('parts of a limited run are put together into its report', () async {
    await mutate([
      [5, 5],
    ], force: true);
    final whole = statuses();
    for (final index in [1, 2]) {
      await mutate(
        [
          [5, 5],
        ],
        force: true,
        arguments: ['--shard', '$index/2'],
      );
      package.file('report.json').copySync(at('p$index.json'));
    }
    expect(
      await run([
        'merge',
        at('p1.json'),
        at('p2.json'),
        '--report',
        at('merged.json'),
        '--html',
        at('merged.html'),
      ], package.io),
      1,
    );
    expect(statuses('merged.json'), whole);
    expect(
      package.read('merged.html'),
      contains('<title>Mutation report, some lines only</title>'),
    );
    expect(report('merged.json')['config'], {
      'mutatorsVersion': 2,
      'lines': {
        'lib/a.dart': [
          [5, 5],
        ],
      },
    });
  });

  test(
    '--html: the title says that the report is not of whole files',
    () async {
      await mutate(
        [
          [2, 2],
        ],
        arguments: ['--html', at('page.html')],
      );
      expect(
        package.read('page.html'),
        contains('<title>Mutation report, some lines only</title>'),
      );
    },
  );
}
