import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// An old name and the new one.
typedef Rename = (String, String);

/// What `dart fix` does with the code of an app.
Set<Rename> readFixes() {
  final fixes = File('lib/fix_data.yaml').readAsStringSync();
  // For a parameter, both names are next to each other. A class and a typedef
  // are the element that changes, and only have a new name in the change.
  final rename = RegExp(
    r"(?:\boldName|\bclass|\btypedef): '(\w+)'"
    r"(?:\s+changes:\s+- kind: 'rename')?"
    r"\s+newName: '(\w+)'",
  );
  final matches = rename.allMatches(fixes).toList();
  expect(
    matches,
    hasLength('newName:'.allMatches(fixes).length),
    reason: 'this test has to understand every rename',
  );
  return {for (final match in matches) (match[1]!, match[2]!)};
}

/// What the tables of the migration guide say that `dart fix` does.
///
/// Those tables have a third column, which is empty or a "No" in the rows that
/// are left to the reader. For example, this row is for `dart fix`:
///
/// ```md
/// | `pageController` | `controller` | Yes |
/// ```
Set<Rename> readGuide() {
  List<String> namesIn(String cell) {
    return [for (final name in RegExp('`(.*?)`').allMatches(cell)) name[1]!];
  }

  final renames = <Rename>{};
  for (final line in File('MIGRATION.md').readAsLinesSync()) {
    final cells = [for (final cell in line.split('|')) cell.trim()];
    if (cells case ['', final before, final after, final mark, '']) {
      if (const {'', 'no'}.contains(mark.toLowerCase())) continue;
      final oldNames = namesIn(before);
      final newNames = namesIn(after);
      expect(newNames, hasLength(oldNames.length), reason: line);
      for (final (i, oldName) in oldNames.indexed) {
        renames.add((oldName, newNames[i]));
      }
    }
  }
  return renames;
}

void main() {
  test('the migration guide and dart fix have the same renames', () {
    final guide = readGuide();
    expect(guide, isNotEmpty);
    expect(readFixes(), guide);
  });
}
