import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arena_checks.dart';
import 'package:reflex_fighters/game/arenas.dart';
import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart' show Color;
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/pickup.dart';

// No fighter trapped between two walls: every stretch of floor or ledge shut in by walls (any material: breaking one
// isn't counted on), or by a wall and the world's edge, has a way out the CPU's route finder knows; a narrow one
// (under 300 px) can also be got into. And no item lands behind a wall too close to the edge for a fighter to fit.

Arena arena(String pieces, {int width = 2400}) => Arena.parse('''
{
  "id": "pockettest",
  "name": "Pocket Test",
  "theme": "desk",
  "width": $width,
  "height": 1350,
  "p1": {"x":400,"height":0},
  "p2": {"x":2000,"height":0},
  "itemWeights": {},
  "pieces": [$pieces]
}''');

void main() {
  test('every playable arena passes the pocket check', () {
    for (final a in Arenas.playable) {
      expect(ArenaChecks.pocketProblems(a), isEmpty, reason: a.id);
    }
  });

  test('a 130 px pocket between two cement walls, with nothing to climb out by, fails it', () {
    // Wall faces 1015 and 1145: 130 px between them.
    final a = arena('{"kind":"wall","x":1000,"base":0,"material":"cement"}, {"kind":"wall","x":1160,"base":0,"material":"cement"}');
    final pockets = ArenaChecks.pockets(a);
    expect(pockets.where((p) => p.$3 == 0 && (p.$2 - p.$1 - 130).abs() < 1), hasLength(1));
    final problems = ArenaChecks.pocketProblems(a).where((p) => p.contains('130 px')).toList(); // (the far side is cut off too)
    expect(problems, hasLength(1));
    expect(problems.single, contains('no way out'));
  });

  test('brick and paper walls count too (breaking one is not a way out)', () {
    for (final material in ['brick', 'paper']) {
      final a = arena('{"kind":"wall","x":1000,"base":0,"material":"$material"}, {"kind":"wall","x":1160,"base":0,"material":"$material"}');
      expect(ArenaChecks.pocketProblems(a), isNotEmpty, reason: material);
    }
  });

  test('a pocket with a ledge to climb out by passes; so does a wall right at the world\'s edge (no room behind it)', () {
    // A wide room behind a wall, with steps up to a ledge over the wall: in and out.
    final room = arena('{"kind":"wall","x":1600,"base":0,"material":"cement"},'
        '{"kind":"ledge","x":1800,"height":150,"width":200}, {"kind":"ledge","x":1700,"height":300,"width":200}, {"kind":"ledge","x":1560,"height":450,"width":200}',
        width: 2400);
    expect(ArenaChecks.pockets(room), isNotEmpty);
    expect(ArenaChecks.pocketProblems(room), isEmpty);
    final flush = arena('{"kind":"wall","x":70,"base":0,"material":"paper"}');
    expect(ArenaChecks.pockets(flush).where((p) => p.$1 < 70), isEmpty); // (nothing behind it: only the main floor, player 1's)
    expect(ArenaChecks.pocketProblems(flush), isEmpty);
  });

  test('Dracula\'s Doorstep: no item of any kind appears in (or right by) the spike wall on the 440-high ledge; some still land on that ledge', () {
    final layout = Arenas.byId('dracula').layout;
    final spikes = layout.spikeWalls.singleWhere((w) => w.baseHeight == 440);
    Fighter make(double x) => Fighter(color: const Color(0xFF000000), input: PlayerInput(), facingRight: true, startPosition: Vector2(x, 600));
    final kinds = MatchController(make(400), make(2000), random: Random(1)).items.map((i) => i.kind).toSet();
    var onIt = 0;
    for (var i = 0; i < 300; i++) {
      for (final item in MatchController(make(400), make(2000), random: Random(i)).items) {
        final spot = item.pickSpot(const [200, 2300], const [], layout);
        if (spot == null) continue;
        final (x, ledge) = spot;
        if (ledge == null || ledge.height != 440) continue;
        onIt++;
        final gap = (x - spikes.centreX).abs() - spikes.width / 2 - item.width / 2;
        expect(gap, greaterThanOrEqualTo(FloorPickup.spikeClearance - 1e-6), reason: '${item.kind} at $x (try $i)');
      }
    }
    expect(kinds.length, greaterThan(5)); // (every kind tried)
    expect(onIt, greaterThan(20)); // (the ledge still gets items)
  });

  test('no item lands behind a wall standing too close to the world\'s edge for a fighter to get there', () {
    final a = arena('{"kind":"wall","x":70,"base":0,"material":"paper"}, {"kind":"wall","x":2330,"base":0,"material":"paper"}');
    for (var i = 0; i < 400; i++) {
      final item = StickPickup(random: Random(i))..dropWeight = 1;
      final spot = item.pickSpot(const [1200], const [], a.layout);
      if (spot == null || spot.$2 != null) continue;
      expect(spot.$1, inInclusiveRange(85, 2315), reason: 'seed $i');
    }
  });
}
