import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:snowflake/snowflake/geometry.dart';
import 'package:snowflake/snowflake/svg_flakes.dart';

/// Run with flutter test tools/bake_flakes.dart after editing assets/flakes.
void main() {
  test('build bundled snowflake geometry', () {
    final out = BytesBuilder();
    void count(int n) => out.add(
      (ByteData(4)..setUint32(0, n, Endian.little)).buffer.asUint8List(),
    );
    void writeCuts(List<Cut> cuts) {
      count(cuts.length);
      for (final cut in cuts) {
        count(cut.length);
        final points = ByteData(cut.length * 8);
        for (var i = 0; i < cut.length; i++) {
          points.setFloat32(i * 8, cut[i].dx, Endian.little);
          points.setFloat32(i * 8 + 4, cut[i].dy, Endian.little);
        }
        out.add(points.buffer.asUint8List());
      }
    }

    final files =
        Directory('assets/flakes').listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      if (!file.path.endsWith('.svg') || file.path.endsWith('_fixedColors.svg')) {
        continue;
      }
      final name = file.uri.pathSegments.last.split('.').first;
      final bytes = utf8.encode(name);
      count(bytes.length);
      out.add(bytes);
      final svg = file.readAsStringSync();
      writeCuts(flakeFromSvg(svg));
      final stages = flakeStagesFromSvg(svg);
      count(stages.length);
      stages.forEach(writeCuts);
      count(File('assets/flakes/${name}_fixedColors.svg').existsSync() ? 1 : 0);
    }
    expect(out.length, greaterThan(0));
    File('assets/flakes.bin').writeAsBytesSync(out.takeBytes());
  });
}
