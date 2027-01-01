import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arena.dart';
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/cpu.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';

import 'support/calm_sim.dart';

// 1 PLAYER's first 3 fights of every run: the CPU attacks less often (40%, 60%, 80% of the same opponent's usual), with
// longer waits between attacks; everything else it does is as before. From fight 4 on, and in every other mode, nothing
// changes.

MatchController newMatch() {
  Fighter make(bool right) => Fighter(color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(0, 600), arena: ArenaLayout.standard);
  return MatchController(make(true), make(false), random: Random(1), cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(2)), p1Cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(3)));
}

void main() {
  test('the three numbers in one place: 40%, 60%, 80% for fights 1-3, then as always', () {
    expect(CpuLevel.calmFights, [0.4, 0.6, 0.8]);
    expect([for (var n = 1; n <= 12; n++) CpuLevel.paceFor(n)], [0.4, 0.6, 0.8, 1, 1, 1, 1, 1, 1, 1, 1, 1]);
    expect(CpuBrain(CpuLevel.easy).attackPace, 1); // (a new CPU attacks as always)
  });

  test('the match sets the pace each round: 1 PLAYER by opponent, a new run calm again; 2 PLAYERS, PARTY and the demo never; SIMPLE FIGHTS only in fights 1-3', () {
    final m = newMatch();
    for (final simple in [false, true]) {
      m.simpleFights = simple;
      for (var n = 1; n <= 5; n++) {
        m.labStartMatch(GameMode.survival, opponent: n);
        expect(m.cpu.attackPace, CpuLevel.paceFor(n), reason: 'fight $n, SIMPLE FIGHTS $simple');
        expect(m.p1Cpu.attackPace, 1);
      }
      m.labStartMatch(GameMode.survival); // a new run
      expect(m.cpu.attackPace, 0.4, reason: 'a new run starts calm again');
    }
    m.simpleFights = false;
    m
      ..cpuPlaysP2 = true
      ..labStartMatch(GameMode.twoPlayer);
    expect(m.cpu.attackPace, 1, reason: '2 PLAYERS against the CPU');
    m.startParty(m.all);
    expect(m.cpu.attackPace, 1, reason: 'PARTY');
    m.labGoToTitle();
    m.startDemo();
    expect((m.demo, m.cpu.attackPace, m.p1Cpu.attackPace), (true, 1, 1), reason: 'the title demo');
  });

  test('simulated fights 1-4 (CPU vs CPU, player 1 at the first opponent\'s level): attacks per minute near 40/60/80/100% of before; it walks, jumps and blocks as before, never holds an item for ever, and waits between attacks', () {
    final lines = <String>[];
    for (var n = 1; n <= 4; n++) {
      final before = CalmStats(), after = CalmStats();
      for (var dice = 1; dice <= 6; dice++) {
        // (6 dice: with no items in these fights (see easy_fights_test.dart) the CPU walks less, so its walking is noisier.)
        before.add(simulateFight(n, calm: false, rounds: 100, dice: dice));
        after.add(simulateFight(n, calm: true, rounds: 100, dice: dice));
      }
      final ratio = after.attacksPerMinute / before.attacksPerMinute;
      lines.add('fight $n: before $before\n         after  $after\n         attacks ${(100 * ratio).round()}% of before');
      expect(ratio, closeTo(CpuLevel.paceFor(n), 0.08), reason: 'fight $n: ${(100 * ratio).round()}%');
      if (n == 4) {
        expect((after.attacks, after.time, after.timeOuts), (before.attacks, before.time, before.timeOuts), reason: 'fight 4: exactly as before');
        continue;
      }
      // Not asleep: it walks and jumps (jump attacks aside: they are attacks) at least as much, and blocks hardly more.
      expect(after.walkedPerSecond, greaterThan(0.85 * before.walkedPerSecond), reason: 'fight $n walks');
      expect(after.jumpsPerMinute, greaterThan(0.85 * before.jumpsPerMinute), reason: 'fight $n jumps');
      expect(after.blockingShare, lessThan(before.blockingShare + 0.025), reason: 'fight $n blocks no more to fill the time');
      expect(after.longestHold, lessThan(25), reason: 'fight $n: an item is used or thrown away in the end');
      final wait = CpuBrain.calmBase + CpuBrain.calmGap * (1 / CpuLevel.paceFor(n) - 1);
      expect(after.shortestGap, greaterThanOrEqualTo(wait - 1e-6), reason: 'fight $n: at least $wait s between two attacks');
    }
    // ignore: avoid_print
    print(lines.join('\n'));
  });
}
