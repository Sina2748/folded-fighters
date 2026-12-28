import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arena.dart';
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/fighter_art.dart';
import 'package:reflex_fighters/game/folded/folded_prism_art.dart';
import 'package:reflex_fighters/game/scale.dart';

// The soft shadows drawn every frame (each fighter's ground shadow, each floor item's, the figure's and the front
// arm's) use no mask filter: a blurred shape that moves or changes every frame made the web's drawing engine
// (CanvasKit) make about 5 new textures a frame, and the tab's memory grew all night in the title demo.

/// [draw] on a [w] x [h] picture: its pixels' alpha, row by row.
Future<List<int>> alphas(int w, int h, void Function(Canvas) draw) async {
  final r = PictureRecorder();
  draw(Canvas(r));
  final image = await r.endRecording().toImage(w, h);
  final data = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return [for (var i = 3; i < data.length; i += 4) data[i]];
}

/// A folded Prism in guard, facing [right], drawn [zoom] times its size with [margin] px around its own box.
const zoom = 3.0, margin = 40.0;

(Fighter, FoldedPrismArt) guard({required bool right}) {
  final f = Fighter(
      color: const Color(0xFF3FA9F5),
      art: FoldedSwitchArt(),
      input: PlayerInput(),
      facingRight: right,
      startPosition: Vector2(600, 1230),
      arena: const ArenaLayout(width: 2400, edgeMargin: 60));
  final art = (f.art as FoldedSwitchArt).folded;
  for (var i = 0; i < 120; i++) {
    art.update(1 / 60, f);
  }
  return (f, art);
}

/// The fighter drawn on [back] (null: transparent): the size of the picture and its RGBA bytes.
Future<(int, int, List<int>)> drawn(Fighter f, FoldedPrismArt art, {Color? back}) async {
  final w = ((f.size.x + 2 * margin) * zoom).ceil(), h = ((f.size.y + 2 * margin) * zoom).ceil();
  final r = PictureRecorder();
  final c = Canvas(r);
  if (back != null) c.drawColor(back, BlendMode.src);
  c
    ..scale(zoom)
    ..translate(margin, margin);
  art.render(c, f);
  final image = await r.endRecording().toImage(w, h);
  final data = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  return (w, h, data);
}

/// One shadow of the figure alone: how much darker each pixel is (0..255, on white) with [paint] on than with it off,
/// and the figure's own solid pixels' box (on a transparent picture).
Future<(int, Map<int, int>, Rect)> shadowOf(Fighter f, FoldedPrismArt art, Paint paint) async {
  const white = Color(0xFFFFFFFF);
  final (w, h, on) = await drawn(f, art, back: white);
  final colour = paint.color;
  paint.color = const Color(0x00000000); // (a layer with no opacity is not drawn)
  final (_, _, off) = await drawn(f, art, back: white);
  paint.color = colour;
  final darker = <int, int>{};
  for (var i = 0; i < w * h; i++) {
    final d = ((off[4 * i] + off[4 * i + 1] + off[4 * i + 2]) - (on[4 * i] + on[4 * i + 1] + on[4 * i + 2])) ~/ 3;
    if (d > 0) darker[i] = d;
  }
  final (_, _, solid) = await drawn(f, art);
  var box = Rect.zero;
  for (var i = 0; i < w * h; i++) {
    if (solid[4 * i + 3] < 255) continue;
    final p = Rect.fromLTWH((i % w).toDouble(), (i ~/ w).toDouble(), 1, 1);
    box = box == Rect.zero ? p : box.expandToInclude(p);
  }
  return (w, darker, box);
}

/// How many pixels [paint]'s shadow darkens drawn sharp (its blur taken off for one drawing).
Future<int> sharpCount(Fighter f, FoldedPrismArt art, Paint paint) async {
  final blur = paint.imageFilter;
  paint.imageFilter = null;
  final (_, darker, _) = await shadowOf(f, art, paint);
  paint.imageFilter = blur;
  return darker.length;
}

void main() {
  test('the paints of the four shadows drawn every frame have no mask filter', () {
    expect(SoftShadow.paint.maskFilter, isNull, reason: 'the fighters\' ground shadow and the floor items\' shadow');
    expect(SoftShadow.paint.shader, isNotNull, reason: 'one gradient made once');
    for (final art in [FoldedPrismArt(), FoldedPrismArt.ember(), FoldedPrismArt.moss(), FoldedPrismArt.violet()]) {
      expect(art.shadowPaints, hasLength(3));
      for (final p in art.shadowPaints) {
        expect(p.maskFilter, isNull, reason: 'the figure\'s and the front arm\'s shadow');
      }
      expect(art.shadowPaints.take(2).every((p) => p.imageFilter != null), isTrue, reason: 'the layer is blurred instead');
    }
  });

  test('no mask filter in the files that draw them, but the classic shield\'s (not in normal play)', () {
    int count(String file) => RegExp('maskFilter').allMatches(File(file).readAsStringSync()).length;
    expect(count('lib/game/fighter_game.dart'), 0);
    expect(count('lib/game/folded/folded_prism_art.dart'), 0);
    expect(count('lib/game/fighter_art.dart'), 1); // (FighterArt._drawShield's glow: the classic look only)
  });

  test('SoftShadow.oval: darkest in the middle, fading out a little past the oval, nothing outside; nothing at alpha 0', () async {
    const w = 200, h = 100;
    const r = Rect.fromLTWH(50, 30, 100, 40);
    final a = await alphas(w, h, (c) => SoftShadow.oval(c, r, 0.5));
    int at(int x, int y) => a[y * w + x];
    expect(at(100, 50), closeTo(0.5 * 255, 3)); // the middle: the alpha asked for
    expect(at(140, 50), lessThan(at(120, 50))); // fading towards the ends
    expect(at(120, 50), lessThan(at(100, 50)));
    expect(at(100, 64), lessThan(at(100, 50))); // and towards the top and bottom
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (!r.inflate(6).contains(Offset(x + .5, y + .5))) expect(at(x, y), 0, reason: '($x, $y)');
      }
    }
    expect((await alphas(w, h, (c) => SoftShadow.oval(c, r, 0))).every((v) => v == 0), isTrue);
    expect((await alphas(w, h, (c) => SoftShadow.oval(c, Rect.zero, 1))).every((v) => v == 0), isTrue);
  });

  group('the folded figure\'s shadows (in guard)', () {
    setUp(() => FoldedArt.freezePose = FreezePose.guard);
    tearDown(() => FoldedArt.freezePose = FreezePose.off);
    final px = fighterScale * FoldedPrismArt.figureScale * zoom; // one figure unit in the picture's pixels

    for (final right in [true, false]) {
      test('the figure\'s: drawn, soft at the edge, behind the figure and a few px down and back (facing ${right ? 'right' : 'left'})', () async {
        final (f, art) = guard(right: right);
        final (w, darker, box) = await shadowOf(f, art, art.shadowPaints[0]);
        expect(darker.length, greaterThan(500), reason: 'drawn');
        final most = darker.values.reduce((a, b) => a > b ? a : b);
        expect(most, closeTo(0.35 * 255, 6), reason: '35% black at its darkest, on white');
        expect(darker.values.where((d) => d < most / 2).length, greaterThan(darker.length / 5), reason: 'soft: a wide fading edge');
        expect(darker.values.toSet().length, greaterThan(20), reason: 'soft: many shades, not one flat one');
        expect(darker.length, greaterThan(1.3 * await sharpCount(f, art, art.shadowPaints[0])), reason: 'soft: spreads past the sharp shape');
        // Where: around the figure's own box, moved (3, 4) units (forward is +x: mirrored facing left).
        var sx = 0.0, sy = 0.0, n = 0.0;
        for (final MapEntry(key: i, value: d) in darker.entries) {
          final x = i % w + .5, y = i ~/ w + .5;
          expect(box.inflate(14 * px).contains(Offset(x, y)), isTrue, reason: 'near the figure: ($x, $y)'); // (offset 4 + 3 sigma of 3, units)
          sx += x * d;
          sy += y * d;
          n += d;
        }
        final shift = Offset(sx / n, sy / n) - box.center, back = right ? 1 : -1;
        expect(shift.dx * back, greaterThan(0), reason: 'moved ${right ? 'right' : 'left'} (+x is forward, mirrored)');
        expect(shift.dy, greaterThan(0), reason: 'moved down');
      });
    }

    test('the front arm\'s: drawn, soft at the edge, on the front upper body, lighter and smaller than the figure\'s', () async {
      final (f, art) = guard(right: true);
      final (w, darker, box) = await shadowOf(f, art, art.shadowPaints[1]);
      final (_, whole, _) = await shadowOf(f, art, art.shadowPaints[0]);
      expect(darker.length, greaterThan(100), reason: 'drawn');
      expect(darker.length, lessThan(whole.length), reason: 'smaller than the whole figure\'s');
      final most = darker.values.reduce((a, b) => a > b ? a : b);
      expect(most, lessThanOrEqualTo(0.3 * 255 + 3), reason: '30% black at most');
      expect(darker.values.where((d) => d < most / 2).length, greaterThan(darker.length / 5), reason: 'soft: a wide fading edge');
      expect(darker.values.toSet().length, greaterThan(10), reason: 'soft: many shades');
      expect(darker.length, greaterThan(1.3 * await sharpCount(f, art, art.shadowPaints[1])), reason: 'soft: spreads past the sharp shape');
      var sx = 0.0, sy = 0.0, n = 0.0;
      for (final MapEntry(key: i, value: d) in darker.entries) {
        sx += (i % w + .5) * d;
        sy += (i ~/ w + .5) * d;
        n += d;
      }
      expect(sx / n, greaterThan(box.center.dx), reason: 'on the front half (the guard arm is up in front)');
      expect(sy / n, lessThan(box.top + box.height / 2), reason: 'on the upper half');
    });
  });
}
