import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:reflex_fighters/game/arenas.dart';
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/cpu.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/pickup.dart' show ItemKind;

// 1 PLAYER's fights 1 to 4 simulated CPU against CPU, in the arenas 1 PLAYER gives them (the playable and easy lists
// shuffled, as the game does): player 1 plays at the first opponent's level (a new player, roughly: it uses items and
// stations), the CPU at each fight's level. [easyRules]: with 1 PLAYER's easier first fights (see EasyFights), as the
// game plays them; false: as they were before.

/// One fight's numbers over many rounds.
class EasyStats {
  int rounds = 0, timeOuts = 0, stationKos = 0, cpuPunches = 0, cpuOtherAttacks = 0, cpuPickups = 0, cpuStationUses = 0;
  int warmUps = 0, warmUpKos = 0, warmUpCpuAttacks = 0;
  double fightTime = 0; // seconds of real fight (not the warm-up)
  final items = <ItemKind, int>{}; // items that appeared in the first 30 s of fight 1 (the warm-up), by kind

  double get averageFight => fightTime / rounds;
  double get timeOutShare => timeOuts / rounds;

  /// Kinds with at least one item in the warm-up, per warm-up: how many of the rounds saw each kind.
  final kindSeen = <ItemKind, int>{};

  @override
  String toString() =>
      'real fight ${averageFight.toStringAsFixed(1)} s, time-outs $timeOuts of $rounds (${(100 * timeOutShare).toStringAsFixed(1)}%), '
      'station KOs $stationKos (${(100 * stationKos / rounds).toStringAsFixed(1)}%), CPU: punches $cpuPunches, other attacks $cpuOtherAttacks, '
      'items picked up $cpuPickups, station uses $cpuStationUses';
}

/// The knockouts a station's weapon does.
const stationCauses = {KoCause.missile, KoCause.drone, KoCause.airStrike};

/// [rounds] rounds of fight [opponent] (each the start of a fresh run's fight), with dice [dice]. [firstSeconds]: how
/// long at the start of fight 1 the items are counted (the warm-up's length).
EasyStats simulateEasy(int opponent, {required bool easyRules, int rounds = 100, int dice = 1, double firstSeconds = 30}) {
  Fighter make(bool right) => Fighter(
      color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(0, Arena.desk.floorY), arena: Arena.desk.layout);
  final m = MatchController(make(true), make(false),
      random: Random(dice), cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(dice + 1)), p1Cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(dice + 2)))
    ..arenas = Arenas.shuffled(Random(dice + 10))
    ..easyArenas = Arenas.shuffled(Random(dice + 20), from: Arenas.easy)
    ..easyFightRules = easyRules
    ..useArenas();
  final s = EasyStats();
  const dt = 1 / 60;
  final cpu = m.p2;
  while (s.rounds < rounds) {
    m.labStartMatch(GameMode.survival, opponent: opponent);
    m.labSetCpuVsCpu(true);
    var sinceStart = 0.0, warm = false;
    final seenKinds = <ItemKind>{};
    final onFloor = {for (final i in m.items) i: i.onFloor};
    var held = cpu.holdsItem, inside = cpu.inStation != null;
    for (var frame = 0; frame < 120 * 60 && m.phase != MatchPhase.roundOver && m.phase != MatchPhase.matchOver; frame++) {
      m.p1Cpu.level = CpuLevel.forOpponent(1); // (the match copies the CPU's level to player 1 each round)
      final fighting = m.phase == MatchPhase.fighting, warmUp = m.inWarmUp;
      final stateWas = cpu.state, shovedWas = m.p1.isShoved, sawWas = cpu.sawRunning, airWas = cpu.isAirborne;
      final minesWere = m.mines.where((x) => identical(x.owner, cpu)).length, trailsWere = m.trails.where((t) => identical(t.owner, cpu)).length;
      m.update(dt);
      if (fighting) sinceStart += dt;
      if (warmUp) warm = true;
      if (fighting && !warmUp) s.fightTime += dt;
      if (fighting) {
        // What the CPU really did this frame (not what it decided: a punch it decided may become a hop, see CpuBrain).
        final started = cpu.state != stateWas;
        // (From the ground, empty-handed; a booth too. One begun on the ground just as it stepped off a ledge counts as a
        // punch, not a jump attack.)
        final punch = started && cpu.state == FighterState.attacking && !cpu.holdsItem && (!cpu.isAirAttack || !airWas);
        final other = (started && cpu.state == FighterState.attacking && !punch) ||
            (started && cpu.state == FighterState.throwing) ||
            (!shovedWas && m.p1.isShoved && cpu.state == FighterState.dashing) ||
            (!sawWas && cpu.sawRunning) ||
            m.mines.where((x) => identical(x.owner, cpu)).length > minesWere ||
            m.trails.where((t) => identical(t.owner, cpu)).length > trailsWere;
        if (warmUp) {
          if (punch || other) s.warmUpCpuAttacks++;
        } else {
          if (punch) s.cpuPunches++;
          if (other) s.cpuOtherAttacks++;
        }
      }
      if (!held && cpu.holdsItem) s.cpuPickups++;
      held = cpu.holdsItem;
      if (!inside && cpu.inStation != null) s.cpuStationUses++;
      inside = cpu.inStation != null;
      if (opponent == 1 && fighting && sinceStart <= firstSeconds) {
        for (final i in m.items) {
          if (i.onFloor && !onFloor[i]!) {
            s.items[i.kind] = (s.items[i.kind] ?? 0) + 1;
            seenKinds.add(i.kind);
          }
        }
      }
      for (final i in m.items) {
        onFloor[i] = i.onFloor;
      }
    }
    if (warm) s.warmUps++;
    for (final k in seenKinds) {
      s.kindSeen[k] = (s.kindSeen[k] ?? 0) + 1;
    }
    s.rounds++;
    if (m.roundTimeLeft <= 0) s.timeOuts++;
    if (m.fighters.any((f) => f.state == FighterState.defeated && stationCauses.contains(f.koCause))) s.stationKos++;
  }
  s.warmUpKos = m.warmUpKos;
  return s;
}
