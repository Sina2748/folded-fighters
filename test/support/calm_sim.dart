import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:reflex_fighters/game/arena.dart';
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/cpu.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';

// 1 PLAYER's fights simulated CPU against CPU: player 1 plays at the first opponent's level (a new player, roughly),
// the CPU at fight [opponent]'s level, in the arenas 1 PLAYER gives that fight. [calm]: with the first fights' calmer
// attack pace (CpuLevel.calmFights), as the game plays them; false: the CPU attacks as often as it used to.

/// One fight's numbers over many rounds.
class CalmStats {
  int rounds = 0, timeOuts = 0, attacks = 0, jumps = 0;
  double time = 0, walked = 0, blocking = 0, longestHold = 0, shortestGap = double.infinity;

  double get jumpsPerMinute => jumps / time * 60;
  double get walkedPerSecond => walked / time;
  double get blockingShare => blocking / time;

  double get attacksPerMinute => attacks / time * 60;
  double get averageRound => time / rounds;
  double get timeOutShare => timeOuts / rounds;

  void add(CalmStats o) {
    rounds += o.rounds;
    timeOuts += o.timeOuts;
    attacks += o.attacks;
    time += o.time;
    jumps += o.jumps;
    walked += o.walked;
    blocking += o.blocking;
    longestHold = max(longestHold, o.longestHold);
    shortestGap = min(shortestGap, o.shortestGap);
  }

  @override
  String toString() =>
      '${attacksPerMinute.toStringAsFixed(1)} attacks/min, rounds ${averageRound.toStringAsFixed(1)} s, time-outs $timeOuts of $rounds (${(100 * timeOutShare).toStringAsFixed(1)}%); '
      'walks ${walkedPerSecond.round()} px/s, ${jumpsPerMinute.toStringAsFixed(1)} jumps/min, blocking ${(100 * blockingShare).toStringAsFixed(1)}%, longest item hold ${longestHold.toStringAsFixed(1)} s';
}

/// [rounds] rounds of fight [opponent] (each a fresh round of it), with dice [dice].
CalmStats simulateFight(int opponent, {required bool calm, int rounds = 100, int dice = 1}) {
  Fighter make(bool right) => Fighter(color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(0, 600), arena: ArenaLayout.standard);
  final m = MatchController(make(true), make(false), random: Random(dice), cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(dice + 1)), p1Cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(dice + 2)));
  final s = CalmStats();
  const dt = 1 / 60;
  while (s.rounds < rounds) {
    m.labStartMatch(GameMode.survival, opponent: opponent);
    m.labSetCpuVsCpu(true);
    final before = m.cpu.attacksStarted;
    var t = 0.0, held = 0.0;
    double? lastAttack;
    final cpu = m.p2;
    for (var frame = 0; frame < 75 * 60 && m.phase != MatchPhase.roundOver && m.phase != MatchPhase.matchOver; frame++) {
      m.p1Cpu.level = CpuLevel.forOpponent(1); // (the match copies the CPU's level to player 1 each round)
      if (!calm) m.cpu.attackPace = 1;
      final fighting = m.phase == MatchPhase.fighting && !m.inWarmUp; // (fight 1's warm-up isn't the fight: see easy_fights_test.dart)
      final x = cpu.position.x, wasAir = cpu.isAirborne, attacksWere = m.cpu.attacksStarted;
      m.update(dt);
      if (!fighting) continue;
      t += dt;
      if (cpu.input.left || cpu.input.right) s.walked += (cpu.position.x - x).abs();
      if (cpu.isAirborne && !wasAir && cpu.state == FighterState.jumping && m.cpu.attacksStarted == attacksWere) s.jumps++; // (not a jump attack: that counts as an attack)
      if (cpu.isBlocking) s.blocking += dt;
      if (m.cpu.attacksStarted > attacksWere) {
        if (lastAttack != null) s.shortestGap = min(s.shortestGap, t - lastAttack);
        lastAttack = t;
      }
      held = cpu.holdsItem && !cpu.holdsStick ? held + dt : 0; // (an item it must use: the stick it just swings)
      s.longestHold = max(s.longestHold, held);
    }
    s
      ..rounds += 1
      ..time += t
      ..attacks += m.cpu.attacksStarted - before;
    if (m.roundTimeLeft <= 0) s.timeOuts++;
  }
  return s;
}
