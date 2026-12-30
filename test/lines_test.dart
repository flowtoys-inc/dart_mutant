import 'package:dart_mutant/src/lines.dart';
import 'package:test/test.dart';

void main() {
  group('parseLines', () {
    test('ranges of lines, from 1, both ends in them', () {
      expect(
        parseLines([
          [12, 14],
          [3, 3],
          [1, 1],
        ]),
        [(first: 12, last: 14), (first: 3, last: 3), (first: 1, last: 1)],
      );
    });

    test('no range at all is a limit too', () {
      expect(parseLines(<Object?>[]), isEmpty);
    });

    for (final (name, value) in <(String, Object?)>[
      ('nothing', null),
      ('a number', 3),
      ('a list of numbers', [3, 4]),
      (
        'one number',
        [
          [3],
        ],
      ),
      (
        'three numbers',
        [
          [3, 4, 5],
        ],
      ),
      (
        'a first that is no whole number',
        [
          ['3', 4],
        ],
      ),
      (
        'a last that is no whole number',
        [
          [3, 4.5],
        ],
      ),
      (
        'line 0',
        [
          [0, 4],
        ],
      ),
      (
        'the wrong way round',
        [
          [4, 3],
        ],
      ),
      (
        'a good range and a bad one',
        [
          [3, 4],
          [4, 3],
        ],
      ),
    ]) {
      test('$name is none', () => expect(parseLines(value), isNull));
    }
  });

  test('linesJson: what parseLines reads', () {
    const lines = [(first: 12, last: 14), (first: 3, last: 3)];
    expect(linesJson(lines), [
      [12, 14],
      [3, 3],
    ]);
    expect(parseLines(linesJson(lines)), lines);
  });

  group('touchesLines', () {
    const lines = [(first: 5, last: 7), (first: 10, last: 10)];
    for (final (first, last, touches) in [
      (4, 4, false),
      (5, 5, true),
      (6, 6, true),
      (7, 7, true),
      (8, 9, false),
      (10, 10, true),
      (11, 12, false),
      // Only its last line, only its first, and lines on both sides.
      (3, 5, true),
      (7, 9, true),
      (1, 20, true),
    ]) {
      test('lines $first to $last: $touches', () {
        expect(touchesLines(lines, first: first, last: last), touches);
      });
    }

    test('no range: no line', () {
      expect(touchesLines(const [], first: 1, last: 99), isFalse);
    });
  });

  group('limitsOf', () {
    test('the files a report was limited in', () {
      expect(
        limitsOf({
          'config': {
            'lines': {
              'lib/a.dart': [
                [1, 2],
              ],
              'lib/b.dart': <Object?>[],
            },
          },
        }),
        {
          'lib/a.dart': [(first: 1, last: 2)],
          'lib/b.dart': <LineRange>[],
        },
      );
    });

    test('a report of whole files has none', () {
      expect(
        limitsOf({
          'config': {'mutatorsVersion': 2},
        }),
        isEmpty,
      );
      expect(limitsOf(<String, Object?>{}), isEmpty);
      expect(limitsOf(null), isEmpty);
    });

    test('a limit that cannot be read is not taken for none', () {
      expect(
        limitsOf({
          'config': {'lines': 3},
        }),
        isNull,
      );
      expect(
        limitsOf({
          'config': {
            'lines': {
              'lib/a.dart': [
                [1, 2],
              ],
              'lib/b.dart': [1, 2],
            },
          },
        }),
        isNull,
      );
    });
  });
}
