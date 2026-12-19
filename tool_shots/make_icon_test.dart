// Generates windows/runner/resources/app_icon.ico (and a preview PNG) from the
// geometry of assets/icon/app_icon.svg. Run explicitly:
//   flutter test tool_shots/make_icon_test.dart
// Uses only dart:ui, no extra packages.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _teal = ui.Color(0xFF0E6B5E); // tokens.dart accent (light)
const _paper = ui.Color(0xFFF5F3EE); // tokens.dart ground (light)

// Lucide "house", in its 24x24 coordinate space.
ui.Path _house() {
  final body = ui.Path()
    ..moveTo(3, 10)
    ..arcToPoint(
      const ui.Offset(3.709, 8.472),
      radius: const ui.Radius.circular(2),
    )
    ..relativeLineTo(7, -5.999)
    ..relativeArcToPoint(
      const ui.Offset(2.582, 0),
      radius: const ui.Radius.circular(2),
    )
    ..relativeLineTo(7, 5.999)
    ..arcToPoint(const ui.Offset(21, 10), radius: const ui.Radius.circular(2))
    ..relativeLineTo(0, 9)
    ..arcToPoint(const ui.Offset(19, 21), radius: const ui.Radius.circular(2))
    ..lineTo(5, 21)
    ..arcToPoint(const ui.Offset(3, 19), radius: const ui.Radius.circular(2))
    ..close();
  final door = ui.Path()
    ..moveTo(15, 21)
    ..relativeLineTo(0, -8)
    ..relativeArcToPoint(
      const ui.Offset(-1, -1),
      radius: const ui.Radius.circular(1),
      clockwise: false,
    )
    ..relativeLineTo(-4, 0)
    ..relativeArcToPoint(
      const ui.Offset(-1, 1),
      radius: const ui.Radius.circular(1),
      clockwise: false,
    )
    ..relativeLineTo(0, 8);
  return ui.Path()
    ..addPath(body, ui.Offset.zero)
    ..addPath(door, ui.Offset.zero);
}

Future<Uint8List> _render(int size) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  final s = size.toDouble();
  c.drawRRect(
    ui.RRect.fromRectAndRadius(
      ui.Rect.fromLTWH(0, 0, s, s),
      ui.Radius.circular(s * 28 / 128),
    ),
    ui.Paint()..color = _teal,
  );
  // Small sizes get a bigger, heavier glyph so they stay legible.
  final small = size <= 32;
  final glyph = s * (small ? 0.66 : 0.5);
  final k = glyph / 24;
  c.save();
  c.translate((s - glyph) / 2, (s - glyph) / 2);
  c.scale(k);
  c.drawPath(
    _house(),
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = small ? 2.2 : 1.75
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..isAntiAlias = true
      ..color = _paper,
  );
  c.restore();
  final img = await rec.endRecording().toImage(size, size);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

Uint8List _packIco(Map<int, Uint8List> pngs) {
  final sizes = pngs.keys.toList()..sort();
  final headerLen = 6 + 16 * sizes.length;
  final total = headerLen + pngs.values.fold<int>(0, (a, b) => a + b.length);
  final out = ByteData(total);
  out.setUint16(0, 0, Endian.little); // reserved
  out.setUint16(2, 1, Endian.little); // type: icon
  out.setUint16(4, sizes.length, Endian.little);
  var offset = headerLen;
  final bytes = out.buffer.asUint8List();
  for (var i = 0; i < sizes.length; i++) {
    final sz = sizes[i];
    final png = pngs[sz]!;
    final e = 6 + 16 * i;
    out.setUint8(e, sz >= 256 ? 0 : sz);
    out.setUint8(e + 1, sz >= 256 ? 0 : sz);
    out.setUint8(e + 2, 0); // palette
    out.setUint8(e + 3, 0); // reserved
    out.setUint16(e + 4, 1, Endian.little); // planes
    out.setUint16(e + 6, 32, Endian.little); // bits per pixel
    out.setUint32(e + 8, png.length, Endian.little);
    out.setUint32(e + 12, offset, Endian.little);
    bytes.setRange(offset, offset + png.length, png);
    offset += png.length;
  }
  return bytes;
}

void main() {
  androidIcons();
  test('generate app_icon.ico', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final pngs = <int, Uint8List>{};
      for (final s in const [16, 24, 32, 48, 64, 128, 256]) {
        pngs[s] = await _render(s);
      }
      File('windows/runner/resources/app_icon.ico')
          .writeAsBytesSync(_packIco(pngs));
      File('assets/icon/app_icon_preview.png')
          .writeAsBytesSync(await _render(512));
    });
    expect(
      File('windows/runner/resources/app_icon.ico').lengthSync(),
      greaterThan(1000),
    );
  });
}

// Android adaptive-icon foreground: transparent, glyph inside the 66/108 safe zone.
Future<Uint8List> _renderForeground(int size) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  final s = size.toDouble();
  final glyph = s * 0.40;
  final k = glyph / 24;
  c.translate((s - glyph) / 2, (s - glyph) / 2);
  c.scale(k);
  c.drawPath(
    _house(),
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..isAntiAlias = true
      ..color = _paper,
  );
  final img = await rec.endRecording().toImage(size, size);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

void androidIcons() {
  test('generate Android launcher icons', () async {
    const res = 'android/app/src/main/res';
    // density -> legacy icon px (48dp) and adaptive layer px (108dp).
    const dens = {
      'mdpi': (48, 108),
      'hdpi': (72, 162),
      'xhdpi': (96, 216),
      'xxhdpi': (144, 324),
      'xxxhdpi': (192, 432),
    };
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      for (final e in dens.entries) {
        File('$res/mipmap-${e.key}/ic_launcher.png')
            .writeAsBytesSync(await _render(e.value.$1));
        File('$res/mipmap-${e.key}/ic_launcher_foreground.png')
            .writeAsBytesSync(await _renderForeground(e.value.$2));
      }
    });
    Directory('$res/mipmap-anydpi-v26').createSync(recursive: true);
    File('$res/mipmap-anydpi-v26/ic_launcher.xml').writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''');
    File('$res/values/colors.xml').writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#0E6B5E</color>
</resources>
''');
    expect(
      File('$res/mipmap-xxxhdpi/ic_launcher.png').lengthSync(),
      greaterThan(500),
    );
  });
}
