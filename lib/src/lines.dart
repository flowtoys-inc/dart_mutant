import 'json.dart';

/// Lines of a file, counted from 1; [first] and [last] are both in it.
typedef LineRange = ({int first, int last});

/// Reads `"lines"` of a plan or of a report: `[[first, last], …]`. `null`
/// for anything else.
List<LineRange>? parseLines(Object? value) {
  if (value is! List) {
    return null;
  }
  final lines = <LineRange>[];
  for (final item in value) {
    if (item is! List || item.length != 2) {
      return null;
    }
    final first = item.first;
    final last = item.last;
    if (first is! int || last is! int || first < 1 || last < first) {
      return null;
    }
    lines.add((first: first, last: last));
  }
  return lines;
}

/// [lines] as [parseLines] reads them.
List<List<int>> linesJson(List<LineRange> lines) => [
  for (final (:first, :last) in lines) [first, last],
];

/// True when one of the lines [first] to [last] is in [lines].
bool touchesLines(
  List<LineRange> lines, {
  required int first,
  required int last,
}) => lines.any((range) => first <= range.last && last >= range.first);

/// The files of the decoded [report] whose mutants were limited to lines,
/// each with its lines: what `reportConfig` wrote. Empty for a report of
/// whole files, and `null` when it has a limit that cannot be read.
Map<String, List<LineRange>>? limitsOf(Object? report) {
  final config = asObject(asObject(report)?['config']);
  if (config == null || !config.containsKey('lines')) {
    return const {};
  }
  final files = asObject(config['lines']);
  if (files == null) {
    return null;
  }
  final limits = <String, List<LineRange>>{};
  for (final MapEntry(key: path, :value) in files.entries) {
    final lines = parseLines(value);
    if (lines == null) {
      return null;
    }
    limits[path] = lines;
  }
  return limits;
}
