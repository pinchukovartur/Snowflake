import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:snowflake/snowflake/geometry.dart';
import 'package:snowflake/snowflake/spiral_tree.dart';
import 'package:snowflake/snowflake/svg_flakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('tree reach handles overlapping, reversed and partial cuts', () {
    Cut strip(double from, double to) => [
      Offset(-2, -from),
      Offset(2, -from),
      Offset(2, -to),
      Offset(-2, -to),
    ];
    expect(spiralPaperReach([], 4), 1);
    expect(spiralPaperReach(snowflakePresets['spiral_star']!, 4), 1);
    // A bridged hole inside a cut represents an island of remaining paper.
    final border = strip(-2, 2);
    final island = strip(.2, .45).reversed.toList();
    final bridged = [
      ...border,
      border.first,
      ...island,
      island.first,
      border.first,
    ];
    expect(
      spiralPaperReach([bridged], 4),
      closeTo(.45 / math.cos(wedgeHalfAngle(4)), .002),
    );
    expect(spiralPaperReach([strip(0, 2)], 4), .05);
    expect(spiralPaperReach([strip(.2, .5)], 4), 1);
    expect(
      spiralPaperReach([strip(.7, 2), strip(.5, .9).reversed.toList()], 4),
      closeTo(.5 / math.cos(wedgeHalfAngle(4)), .002),
    );
    expect(
      spiralPaperReach([strip(.7, 2), strip(.2, .7)], 4),
      closeTo(.2 / math.cos(wedgeHalfAngle(4)), .002),
    );
    expect(
      spiralPaperReach([
        [const Offset(0, 0), const Offset(1, -2), const Offset(0, -2)],
      ], 4),
      1,
    );
  });

  test('bundled geometry matches every SVG and stage', () async {
    await loadSvgFlakes();
    void compare(List<Cut> actual, List<Cut> expected) {
      expect(actual.length, expected.length);
      for (var i = 0; i < actual.length; i++) {
        expect(actual[i].length, expected[i].length);
        for (var j = 0; j < actual[i].length; j++) {
          if ((actual[i][j] - expected[i][j]).distance > 1e-6) {
            fail(
              'Stale geometry at cut $i point $j. Run flutter test tools/bake_flakes.dart',
            );
          }
        }
      }
    }

    for (final file in Directory(
      'assets/flakes',
    ).listSync().whereType<File>()) {
      if (!file.path.endsWith('.svg') || file.path.endsWith('_fixedColors.svg')) {
        continue;
      }
      final name = file.uri.pathSegments.last.split('.').first;
      final svg = file.readAsStringSync();
      final preset = snowflakePresets[name]!;
      compare(preset, flakeFromSvg(svg));
      final stages = flakeStagesFromSvg(svg);
      final loaded = snowflakeStages[name] ?? [];
      final white = File('assets/flakes/${name}_fixedColors.svg').existsSync();
      expect(whiteParts[preset] != null, white);
      expect(
        loaded.length,
        stages.length + (white && stages.isNotEmpty ? 1 : 0),
      );
      for (var i = 0; i < stages.length; i++) {
        compare(loaded[i], stages[i]);
      }
      if (white && stages.isNotEmpty) {
        compare(loaded.last, stages.last);
        expect(whiteParts[loaded.last], same(whiteParts[preset]));
      }
    }
  });
}
