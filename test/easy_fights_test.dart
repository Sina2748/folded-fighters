import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arena.dart' show StationKind;
import 'package:reflex_fighters/game/arenas.dart';
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/cpu.dart';
import 'package:reflex_fighters/game/dart.dart';
import 'package:reflex_fighters/game/easy_fights.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/gamepad.dart' show PadButton;
import 'package:reflex_fighters/game/gas.dart';
import 'package:reflex_fighters/game/items.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/menu_pointer.dart' show InputKind;
import 'package:reflex_fighters/game/pickup.dart' show ItemKind;
import 'package:reflex_fighters/game/screens.dart';
import 'package:reflex_fighters/game/sounds.dart';
import 'package:reflex_fighters/game/stations.dart';
import 'package:reflex_fighters/game/touch_controls.dart';

import 'gamepad_test.dart' show FakePad, keyDown, keyUp, newGame, plugged;
import 'support/easy_sim.dart';

// 1 PLAYER's first three fights of every run are easier (see EasyFights): fight 1 starts with a 30 s warm-up where no
// knockout counts and the CPU only strolls about; in all three the CPU only punches, items come more often and each
// fight has a station of its own kind. From fight 4 on, and in the other modes, nothing changes.

const dt = 1 / 60;

void run(MatchController m, double seconds, {void Function()? each}) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    each?.call();
    m.update(dt);
  }
}

final dragonWall = Arenas.byId('dragonwall'); // (an easy arena with a missile station on the floor)

/// 1 PLAYER in [arena] (pinned: the easy fights' rules go by the opponent, in any arena), fight [opponent], past its
/// countdown. [warmUp]: the staff panel's WARM-UP.
MatchController fight({int opponent = 1, Arena? arena, bool warmUp = true, int seed = 1}) {
  final a = arena ?? dragonWall;
  Fighter make(double x, bool right) => Fighter(color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(x, a.floorY), arena: a.layout);
  final m = MatchController(make(a.p1StartX, true), make(a.p2StartX, false),
      random: Random(seed), cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(seed + 1)), p1Cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(seed + 2)))
    ..setArena(a)
    ..warmUpOn = warmUp;
  if (opponent == 1) {
    m.start(GameMode.survival);
  } else {
    m.labStartMatch(GameMode.survival, opponent: opponent);
  }
  run(m, MatchController.countdownTime + dt);
  return m;
}

/// A match like the game's (the arenas looping, the easy ones shuffled), before any match.
MatchController looping({int seed = 1}) {
  Fighter make(bool right) => Fighter(
      color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(0, Arena.desk.floorY), arena: Arena.desk.layout);
  return MatchController(make(true), make(false), random: Random(seed), cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(seed + 1)))
    ..arenas = Arenas.shuffled(Random(seed + 10))
    ..easyArenas = Arenas.shuffled(Random(seed + 20), from: Arenas.easy)
    ..useArenas();
}

void main() {
  test('the numbers, in one place', () {
    expect((EasyFights.warmUpTime, EasyFights.getUpTime, EasyFights.warmUpItems, EasyFights.easyItems, EasyFights.warmUpRecharge, EasyFights.cpuWalk),
        (30, 1.5, 3, 2, 3, 0.5));
    expect(EasyFights.cpuBlock, closeTo(1 / 3, 1e-9));
    expect(EasyFights.stationOrder, [StationKind.missile, StationKind.quadcopter, StationKind.airStrike]);
    expect(MatchController.easyFirstFights, 3);
    expect(CpuLevel.calmFights, [0.4, 0.6, 0.8]); // (kept: the CPU's pace in these fights)
  });

  group('fight 1: the warm-up', () {
    test('30 s with its own countdown: "WARM-UP!" at the end of the countdown, and the round\'s clock doesn\'t run', () {
      final a = dragonWall;
      Fighter make(double x, bool right) => Fighter(color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(x, a.floorY), arena: a.layout);
      final m = MatchController(make(a.p1StartX, true), make(a.p2StartX, false), random: Random(1))
        ..setArena(a)
        ..start(GameMode.survival);
      expect(m.banner, 'OPPONENT 1');
      run(m, MatchController.countdownTime / 2 + dt);
      expect(m.banner, 'WARM-UP!');
      run(m, MatchController.countdownTime / 2);
      expect((m.phase, m.inWarmUp, m.banner), (MatchPhase.fighting, true, ''));
      expect(m.warmUpLeft, closeTo(EasyFights.warmUpTime, 2 * dt));
      run(m, 20);
      expect(m.roundTimeLeft, MatchController.roundTime);
      expect(m.warmUpLeft, closeTo(EasyFights.warmUpTime - 20, 3 * dt));
      expect(m.fightAge, closeTo(20, 3 * dt)); // (the arena's name fades as in any fight)
    });

    test('the CPU never attacks, never picks an item up, never gets into a station; it strolls at half speed, hops now and then, and doesn\'t hug a wall', () {
      var walked = 0.0, hops = 0, nearEnds = 0.0, still = 0.0, longestStill = 0.0, frames = 0;
      for (final seed in [1, 2, 3, 4]) {
        final m2 = fight(seed: seed);
        for (final (i, item) in m2.items.indexed) {
          item.place(m2.p2.position.x + 60 * (i - 3)); // (items all around it too)
        }
        final cpu2 = m2.p2, world = cpu2.arena;
        var wasAir = false;
        var stillFor = 0.0;
        for (var t = 0.0; t < EasyFights.warmUpTime - 0.1; t += dt) {
          final x = cpu2.position.x, walking = cpu2.state == FighterState.walking && !cpu2.isAirborne;
          m2.update(dt);
          frames++;
          expect(m2.cpu.attacksStarted, 0, reason: 'seed $seed: no attack of any kind');
          expect((cpu2.holdsItem, cpu2.inStation), (false, null), reason: 'seed $seed');
          final moved = (cpu2.position.x - x).abs();
          if (walking && cpu2.state == FighterState.walking) {
            expect(moved, lessThanOrEqualTo(Fighter.walkSpeed * EasyFights.cpuWalk * dt + 1e-3), reason: 'seed $seed: half speed');
          }
          walked += moved;
          if (cpu2.isAirborne && !wasAir && cpu2.state == FighterState.jumping) hops++;
          wasAir = cpu2.isAirborne;
          if (cpu2.position.x < world.minX + 100 || cpu2.position.x > world.maxX - 100) nearEnds += dt;
          stillFor = moved < 0.01 ? stillFor + dt : 0;
          if (moved < 0.01) still += dt;
          longestStill = max(longestStill, stillFor);
        }
      }
      final seconds = frames * dt;
      expect(walked / seconds, inInclusiveRange(40, Fighter.walkSpeed * EasyFights.cpuWalk), reason: 'it walks about, px per second');
      expect(hops, greaterThanOrEqualTo(4), reason: 'a hop now and then');
      expect(nearEnds / seconds, lessThan(0.05), reason: 'not by the world\'s ends');
      expect(still / seconds, lessThan(0.5), reason: 'not standing still most of the time');
      expect(longestStill, lessThan(3), reason: 'never stands about for long');
    });

    test('it blocks about 1 in 3 of the punches it could block', () {
      var blocked = 0, landed = 0;
      for (var seed = 1; seed <= 12; seed++) {
        final m = fight(seed: seed)..onBlock = ((_) => blocked++);
        m.onHit = (f) {
          if (identical(f, m.p2)) landed++;
        };
        final p1 = m.p1, cpu = m.p2;
        var wait = 0.0;
        run(m, EasyFights.warmUpTime - 0.2, each: () {
          // Player 1 keeps stepping up to the CPU (on its level) and punching it, once it can be hit.
          p1.input.attackPressed = false;
          wait -= dt;
          if (wait > 0 || !cpu.canBeHit || !p1.canAct || p1.isAirborne || cpu.isAirborne) return;
          final side = cpu.position.x > cpu.arena.minX + 300 ? -1 : 1;
          p1.position.x = cpu.position.x + side * 100;
          p1.facingRight = side < 0;
          p1.input.attackPressed = true;
          wait = 0.7;
        });
      }
      final share = blocked / (blocked + landed);
      expect(blocked + landed, greaterThan(80));
      expect(share, inInclusiveRange(0.2, 0.46), reason: '$blocked of ${blocked + landed} blocked');
    });

    test('a knockout of either fighter doesn\'t count: the knockout as usual, then back up after 1.5 s at a safe spot, and no hit lands for a moment', () {
      final m = fight();
      final p1 = m.p1, cpu = m.p2;
      var kos = 0;
      p1.onKo = cpu.onKo = (_) => kos++;
      // The CPU knocked out by player 1's punch.
      cpu.takeHit(by: p1);
      run(m, dt);
      expect((m.phase, m.run.beaten, m.lastRoundWinner, kos, m.warmUpKos), (MatchPhase.fighting, 0, 0, 1, 1));
      run(m, EasyFights.getUpTime - 3 * dt);
      expect(cpu.state, FighterState.defeated, reason: 'still down');
      run(m, 3 * dt);
      expect((cpu.state, cpu.canBeHit), (FighterState.idle, false), reason: 'back up, not to be hit yet');
      expect(cpu.position.x, cpu.startX, reason: 'at its own start (player 1 is far away)');
      // A punch while it blinks passes through; after it, one lands again (and doesn't count either).
      m.labSetCpuFrozen(true); // (it stands still: no block, no stroll)
      p1.position.x = cpu.position.x - 100;
      p1
        ..facingRight = true
        ..input.attackPressed = true;
      run(m, 0.4);
      expect(cpu.state, isNot(FighterState.defeated));
      run(m, EasyFights.safeTime);
      expect(cpu.canBeHit, isTrue);
      p1.input.attackPressed = true;
      run(m, 0.4);
      expect((cpu.state, m.warmUpKos, m.phase), (FighterState.defeated, 2, MatchPhase.fighting));
      run(m, EasyFights.getUpTime + dt);
      m.labSetCpuFrozen(false);

      // Player 1 knocked out by their own air strike, right by the CPU: up again at the safe spot furthest from it.
      cpu.position.x = p1.startX + 30;
      p1.takeHit(cause: KoCause.airStrike);
      run(m, EasyFights.getUpTime + dt);
      expect((p1.state, m.phase, m.run.beaten, m.lastRoundWinner), (FighterState.idle, MatchPhase.fighting, 0, 0));
      expect((p1.position.x - cpu.position.x).abs(), greaterThan(EasyFights.getUpKeepAway), reason: 'away from the CPU');
      expect(m.safeSpotFor(p1).$1, isNot(p1.startX));
      // Nobody won or lost: the run goes on to the real fight.
      expect(kos, 3);
    });

    test('items come 3 times as often; a station is ready again 3 s after use', () {
      final m = fight();
      for (final item in m.items) {
        expect(item.dropWeight, closeTo(dragonWall.itemWeight(item.kind) * EasyFights.warmUpItems, 1e-9), reason: item.kind.name);
      }
      expect(m.stations.recharge, EasyFights.warmUpRecharge);
      final s = m.stations.all.single;
      expect(m.stations.labEnter(m.p1, StationKind.missile), isTrue);
      run(m, 0.1);
      run(m, Stations.exitHoldTime + 0.1, each: () => m.p1.input.down = true); // (hold S: out early)
      m.p1.input.down = false;
      expect(m.p1.inStation, isNull);
      expect(s.rechargeLeft, inInclusiveRange(EasyFights.warmUpRecharge - 0.2, EasyFights.warmUpRecharge));
      run(m, EasyFights.warmUpRecharge);
      expect(s.ready, isTrue);
    });
  });

  group('fight 1: after the warm-up', () {
    test('"FIGHT!": everyone back at their starts, standing, out of the station, still holding their items; no mines, gasoline, fire or darts; the booth whole and ready; then the full 60 s and knockouts count', () {
      final m = fight();
      final p1 = m.p1, cpu = m.p2, s = m.stations.all.single;
      run(m, 5);
      cpu.position.x += 300;
      p1.pickUpDarts();
      m.mines.add(Mine.placedBy(cpu));
      m.trails.add(GasTrail.pouredBy(cpu));
      m.darts.add(Dart.thrownBy(cpu));
      m.stations.strike(s, 2);
      expect(m.stations.labEnter(p1, StationKind.missile), isTrue);
      expect(p1.inStation, isNotNull);
      for (var t = 0.0; m.inWarmUp && t < 40; t += dt) {
        m.update(dt);
      }
      expect((m.inWarmUp, m.phase, m.banner, m.roundTimeLeft), (false, MatchPhase.countdown, 'FIGHT!', MatchController.roundTime));
      expect((p1.position.x, cpu.position.x), (p1.startX, cpu.startX));
      expect((p1.state, cpu.state, p1.inStation), (FighterState.idle, FighterState.idle, null));
      expect(p1.dartsLeft, Fighter.dartsPerBundle, reason: 'kept');
      expect([...m.mines, ...m.trails, ...m.darts, ...m.bombs], isEmpty);
      expect((s.strikes, s.ready), (0, true));
      expect(m.stations.recharge, Stations.rechargeTime);
      expect(m.itemBoost, EasyFights.easyItems);
      expect((m.cpu.warmUp, m.cpu.punchesOnly, cpu.walkFactor), (false, true, 1));
      run(m, MatchController.countdownTime / 2 + dt);
      expect(m.phase, MatchPhase.fighting);
      run(m, 1);
      expect(m.roundTimeLeft, lessThan(MatchController.roundTime - 0.9));
      p1.takeHit(by: cpu);
      run(m, dt);
      expect((m.phase, m.lastRoundWinner), (MatchPhase.roundOver, 2), reason: 'it counts now');
    });

    test('a new run starts with the warm-up again; fights 2 and 3 have none: knockouts count from the first second', () {
      final m = fight();
      run(m, EasyFights.warmUpTime + MatchController.countdownTime);
      expect((m.inWarmUp, m.phase), (false, MatchPhase.fighting));
      for (final n in [2, 3]) {
        final again = fight(opponent: n);
        expect(again.inWarmUp, isFalse, reason: 'fight $n');
        run(again, 0.5);
        expect(again.roundTimeLeft, lessThan(MatchController.roundTime), reason: 'fight $n');
        again.p1.takeHit(by: again.p2);
        run(again, dt);
        expect((again.phase, again.lastRoundWinner), (MatchPhase.roundOver, 2), reason: 'fight $n');
        run(again, MatchController.roundOverTime + dt);
        expect(again.phase, MatchPhase.matchOver);
        again.restart(); // PLAY AGAIN: fight 1
        run(again, MatchController.countdownTime + dt);
        expect((again.run.opponent, again.inWarmUp), (1, true), reason: 'a new run after fight $n');
      }
    });
  });

  group('fights 1 to 3', () {
    test('the CPU only punches: no items, stations, shoves or jump attacks, and none at all in the warm-up; from fight 4 as usual', () {
      for (var n = 1; n <= 4; n++) {
        final s = simulateEasy(n, easyRules: true, rounds: 40, dice: 7);
        final why = 'fight $n: $s';
        if (n <= 3) {
          expect((s.cpuOtherAttacks, s.cpuPickups, s.cpuStationUses), (0, 0, 0), reason: why);
          expect(s.cpuPunches, greaterThan(10), reason: why);
        } else {
          expect(s.cpuOtherAttacks + s.cpuPickups, greaterThan(10), reason: why);
        }
        expect(s.warmUpCpuAttacks, 0, reason: why);
        expect(s.warmUps, n == 1 ? s.rounds : 0, reason: why);
      }
    });

    test('each fight\'s CPU and items: punches only at its calm pace, items twice as often; none of it from fight 4', () {
      for (var n = 1; n <= 5; n++) {
        final m = fight(opponent: n, warmUp: false);
        final easy = n <= 3;
        expect((m.cpu.punchesOnly, m.cpu.warmUp, m.p2.takesNoItems, m.p1.takesNoItems), (easy, false, easy, false), reason: 'fight $n');
        expect(m.cpu.attackPace, CpuLevel.paceFor(n), reason: 'fight $n');
        expect(m.itemBoost, easy ? EasyFights.easyItems : 1, reason: 'fight $n');
        for (final item in m.items) {
          expect(item.dropWeight, closeTo(dragonWall.itemWeight(item.kind) * m.itemBoost, 1e-9), reason: 'fight $n: ${item.kind.name}');
        }
        expect(m.stations.all, hasLength(1), reason: 'fight $n: the station stays');
      }
    });

    test('the booth in each easy arena is easy to reach from player 1\'s start: in within 5 s, at most 3 jumps', () {
      final withStations = [for (final a in Arenas.easy) if (a.layout.stations.isNotEmpty) a];
      expect(withStations, hasLength(11));
      for (final a in withStations) {
        Fighter make(double x, bool right) => Fighter(color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(x, a.floorY), arena: a.layout);
        final m = MatchController(make(a.p1StartX, true), make(a.p2StartX, false), random: Random(1))
          ..setArena(a)
          ..start(GameMode.twoPlayer);
        run(m, MatchController.countdownTime + dt);
        final guide = CpuBrain(CpuLevel.forOpponent(1), random: Random(2)), s = m.stations.all.single, f = m.p1;
        var t = 0.0, jumps = 0, wasAir = false;
        while (f.inStation == null && t < 10) {
          // Walk there the way the CPU would (over the paper screens, up the ledges), then hold S.
          f.input
            ..left = false
            ..right = false
            ..down = false
            ..jumpPressed = false;
          final onLevel = !f.isAirborne && (f.standingLedge == null ? s.station.height == 0 : s.supports.contains(f.standingLedge));
          if (onLevel && (s.station.x - f.position.x).abs() <= 8) {
            f.input.down = true;
          } else {
            guide.travel(f, s.station.x, s.supports.firstOrNull);
          }
          m.update(dt);
          if (f.isAirborne && !wasAir && f.state == FighterState.jumping) jumps++;
          wasAir = f.isAirborne;
          t += dt;
        }
        expect(f.inStation, isNotNull, reason: a.id);
        expect(t, lessThan(5), reason: '${a.id}: ${t.toStringAsFixed(1)} s');
        expect(jumps, lessThanOrEqualTo(3), reason: '${a.id}: $jumps jumps');
      }
    });
  });

  group('the staff panel\'s WARM-UP', () {
    test('off: fight 1 is a real fight straight away, the rest of the easy fights as before; a change waits for the next run', () {
      final m = looping()..warmUpOn = false;
      m.start(GameMode.survival);
      run(m, MatchController.countdownTime + dt);
      expect((m.inWarmUp, m.cpu.punchesOnly, m.itemBoost, m.stations.all.length), (false, true, EasyFights.easyItems, 1));
      run(m, 0.5);
      expect(m.roundTimeLeft, lessThan(MatchController.roundTime));
      m.warmUpOn = true; // (in the middle of a run: not yet)
      m.labEndRound(2);
      run(m, MatchController.roundOverTime + dt);
      expect(m.phase, MatchPhase.matchOver);
      m.restart(); // the next run: with it
      run(m, MatchController.countdownTime + dt);
      expect(m.inWarmUp, isTrue);
      m.warmUpOn = false; // (turned off during the warm-up: it carries on)
      run(m, 1);
      expect(m.inWarmUp, isTrue);
    });

    test('with SIMPLE FIGHTS: the warm-up (if ticked) and the punches-only CPU too, still with no items and no stations', () {
      for (final warmUp in [true, false]) {
        final m = looping()
          ..simpleFights = true
          ..arenas = Arenas.shuffled(Random(3), from: Arenas.easy)
          ..warmUpOn = warmUp;
        m.start(GameMode.survival);
        run(m, MatchController.countdownTime + dt);
        for (var n = 1; n <= 4; n++) {
          final why = 'WARM-UP ${warmUp ? 'on' : 'off'}, fight $n';
          expect(m.inWarmUp, warmUp && n == 1, reason: why);
          expect(m.cpu.punchesOnly, n <= 3, reason: why);
          expect(m.stations.all, isEmpty, reason: why);
          expect([for (final item in m.items) item.dropWeight], everyElement(0), reason: why);
          final rounds = m.roundsStarted;
          m.labEndRound(1);
          for (var t = 0.0; t < 4 && m.roundsStarted == rounds; t += dt) {
            m.update(dt);
          }
          run(m, MatchController.countdownTime + dt);
        }
      }
    });
  });

  test('from fight 4, and in 2 PLAYERS, PARTY and the demo, nothing changes', () {
    final off = simulateEasy(4, easyRules: false, rounds: 30, dice: 3), on = simulateEasy(4, easyRules: true, rounds: 30, dice: 3);
    expect(on.toString(), off.toString(), reason: 'fight 4 plays exactly as without the easy fights');
    for (final (name, go) in [
      ('2 PLAYERS', (MatchController m) => m.start(GameMode.twoPlayer)),
      ('PARTY', (MatchController m) => m.startParty([m.p1, m.p2])),
      ('the demo', (MatchController m) => m.startDemo()),
      ('fight 4', (MatchController m) => m.labStartMatch(GameMode.survival, opponent: 4)),
    ]) {
      final m = looping();
      go(m);
      run(m, MatchController.countdownTime + dt);
      expect((m.inWarmUp, m.cpu.punchesOnly, m.cpu.warmUp, m.itemBoost, m.stations.recharge, m.p2.takesNoItems, m.p2.walkFactor),
          (false, false, false, 1, Stations.rechargeTime, false, 1),
          reason: name);
      expect(m.banner, '', reason: name);
    }
  });

  testWithGame<FighterGame>('in the game: "WARM-UP" and its countdown where the clock is; pause and "Still there?" stop it too', () => FighterGame(sounds: Sounds(player: (_, _) async {}, loader: (_) async {})),
      (g) async {
    await g.ready();
    g.match.labStartMatch(GameMode.survival);
    g.flow.labFollowMatch();
    void go(double seconds) {
      for (var t = 0.0; t < seconds - 1e-9; t += dt) {
        g.update(dt);
      }
    }

    go(MatchController.countdownTime + dt);
    expect(g.clockShown, ('30', FighterGame.warmUpLabel));
    go(5.5);
    expect(g.clockShown, ('25', FighterGame.warmUpLabel));
    // Paused: the warm-up waits.
    g.flow.handleKey(FlowKey.back);
    expect(g.flow.screen, Screen.paused);
    final left = g.match.warmUpLeft;
    go(3);
    expect(g.match.warmUpLeft, left);
    g.flow.handleKey(FlowKey.back);
    expect(g.flow.screen, Screen.playing);
    // "Still there?" (after the staff panel's 20 s): the warm-up waits too.
    g.flow.staff.nextIdleSeconds(); // 60 -> 20
    go(20.5);
    expect(g.flow.screen, Screen.stillThere);
    final stillLeft = g.match.warmUpLeft;
    go(2);
    expect(g.match.warmUpLeft, stillLeft);
    g.flow.handleKey(FlowKey.other);
    expect(g.flow.screen, Screen.playing);
    go(g.match.warmUpLeft + MatchController.countdownTime / 2 + dt);
    expect(g.clockShown, ('60', 'BEATEN: 0'));
    g.flow.staff.reset();
  });

  test('items in the warm-up: every kind comes at least once in most warm-ups', () {
    final s = simulateEasy(1, easyRules: true, rounds: 40, dice: 11);
    for (final kind in ItemKind.values) {
      if (kind == ItemKind.fan) continue; // (parked: it never drops)
      expect(s.kindSeen[kind] ?? 0, greaterThanOrEqualTo(36), reason: '${kind.name}: in ${s.kindSeen[kind] ?? 0} of 40 warm-ups');
    }
  });

  group('the warm-up\'s resets', () {
    // A player knocked out in the warm-up gets back up, and at its end everyone goes back to their starts: both let go
    // of every button. What is held at that moment drives the fighter again at once (moving and blocking), on the
    // keyboard, a controller and touch; attack and S / Down (the chainsaw, the jetpack, getting into a station) only
    // after a new press; something let go meanwhile doesn't stay on.

    /// 1 PLAYER in the game, fight 1, past its countdown (in the warm-up).
    Future<FighterGame> warmUpGame(FighterGame g, {bool touch = false}) async {
      await g.ready();
      if (touch) g.touchLayout = TouchLayout(const Size(844, 390), const EdgeInsets.only(left: 47, right: 47, bottom: 21));
      g.match.labStartMatch(GameMode.survival);
      g.flow.labFollowMatch();
      if (touch) g.lastInput = InputKind.touch;
      go(g, MatchController.countdownTime + dt);
      expect((g.match.inWarmUp, g.match.phase), (true, MatchPhase.fighting));
      return g;
    }

    /// Player 1 knocked out (it doesn't count), and back up.
    void knockOutAndGetUp(FighterGame g) {
      g.match.p1.takeHit(cause: KoCause.airStrike);
      go(g, dt);
      expect(g.match.p1.state, FighterState.defeated);
      for (var t = 0.0; g.match.p1.state == FighterState.defeated && t < 5; t += dt) {
        g.update(dt); // (the knockout's slow motion too)
      }
      expect((g.match.p1.state, g.match.p1.canBeHit), (FighterState.idle, false), reason: 'back up');
    }

    void toTheRealFight(FighterGame g) {
      for (var t = 0.0; g.match.inWarmUp && t < 40; t += dt) {
        g.update(dt);
      }
      expect((g.match.inWarmUp, g.match.banner), (false, 'FIGHT!'));
    }

    testWithGame<FighterGame>('the keyboard', newGame, (g) async {
      await warmUpGame(g);
      final input = g.match.p1.input;
      const d = LogicalKeyboardKey.keyD, gKey = LogicalKeyboardKey.keyG, f = LogicalKeyboardKey.keyF, s = LogicalKeyboardKey.keyS;
      g.onKeyEvent(keyDown(d), {d});
      g.onKeyEvent(keyDown(gKey), {d, gKey});
      g.onKeyEvent(keyDown(f), {d, gKey, f});
      g.onKeyEvent(keyDown(s), {d, gKey, f, s});
      go(g, dt);
      // Back up after a knockout, D, G, F and S still held: walking right and blocking at once; no punch, no attack held.
      knockOutAndGetUp(g);
      expect((input.right, input.block, input.attack, input.down, input.attackPressed, input.throwAwayPressed), (true, true, false, false, false, false));
      go(g, dt);
      expect(g.match.p1.state, FighterState.blocking);
      // G let go, then another key event with F still held: attack stays off until F is let go and pressed again.
      g.onKeyEvent(keyUp(gKey), {d, f, s});
      go(g, 0.1);
      expect((input.right, input.block, input.attack, input.down), (true, false, false, false));
      expect(g.match.p1.state, FighterState.walking);
      g.onKeyEvent(keyUp(f), {d, s});
      g.onKeyEvent(keyDown(f), {d, f, s});
      expect((input.attack, input.attackPressed), (true, true), reason: 'a new press');
      g.onKeyEvent(keyUp(f), {d, s});
      // Let go while down: not on after getting up.
      knockOutAndGetUp(g);
      expect((input.right, input.down), (true, false));
      g.onKeyEvent(keyUp(d), {s});
      g.onKeyEvent(keyUp(s), {});
      g.onKeyEvent(keyDown(gKey), {gKey});
      g.match.p1.takeHit(cause: KoCause.airStrike);
      go(g, dt);
      g.onKeyEvent(keyUp(gKey), {}); // (let go while down)
      for (var t = 0.0; g.match.p1.state == FighterState.defeated && t < 5; t += dt) {
        g.update(dt);
      }
      expect((input.left, input.right, input.block, input.attack), (false, false, false, false));
      // The warm-up ends with A held and F held, a chainsaw in hand: walking left at "FIGHT!", but no chainsaw running.
      const a = LogicalKeyboardKey.keyA;
      for (var t = 0.0; g.match.warmUpLeft > 0.05 && t < 40; t += dt) {
        g.update(dt);
      }
      g.match.p1.pickUpSaw(); // (pressed just before the end: it runs for a moment)
      g.onKeyEvent(keyDown(a), {a});
      g.onKeyEvent(keyDown(f), {a, f});
      toTheRealFight(g);
      expect((input.left, input.attack, input.attackPressed), (true, false, false));
      go(g, MatchController.countdownTime / 2 + 0.5);
      expect(g.match.phase, MatchPhase.fighting);
      expect(g.match.p1.sawRunning, isFalse, reason: 'no chainsaw by accident at "FIGHT!"');
      expect(g.match.p1.position.x, lessThan(g.match.p1.startX - 10), reason: 'walking left');
      g.onKeyEvent(keyUp(f), {a});
      g.onKeyEvent(keyDown(f), {a, f});
      go(g, 0.2);
      expect(g.match.p1.sawRunning, isTrue, reason: 'pressed again: it runs');
    });

    testWithGame<FighterGame>('a controller', newGame, (g) async {
      await warmUpGame(g);
      final pad = FakePad(0);
      plugged.add(pad);
      go(g, dt);
      final input = g.match.p1.input;
      pad
        ..press(PadButton.dpadRight)
        ..press(PadButton.r1)
        ..press(PadButton.square);
      go(g, dt);
      knockOutAndGetUp(g);
      expect((input.right, input.block, input.attack, input.attackPressed), (true, true, false, false));
      // Another button changes with Square still held: attack stays off until let go and pressed again.
      pad.release(PadButton.r1);
      go(g, dt);
      expect((input.right, input.block, input.attack), (true, false, false));
      pad.release(PadButton.square);
      go(g, dt);
      pad.press(PadButton.square);
      go(g, dt);
      expect(input.attack, isTrue, reason: 'a new press');
      pad.release(PadButton.square);
      // The end of the warm-up: left and block held; right let go just before.
      pad
        ..release(PadButton.dpadRight)
        ..press(PadButton.dpadLeft)
        ..press(PadButton.r1);
      toTheRealFight(g);
      expect((input.left, input.right, input.block), (true, false, true));
      plugged.clear();
    });

    testWithGame<FighterGame>('touch', newGame, (g) async {
      await warmUpGame(g, touch: true);
      expect(g.touchControlsShown, isTrue);
      final l = g.touchLayout!, input = g.match.p1.input;
      void touchDown(int id, Offset at) => g.pointerEvent(PointerDownEvent(pointer: id, position: at, kind: PointerDeviceKind.touch));
      void touchMove(int id, Offset at) => g.pointerEvent(PointerMoveEvent(pointer: id, position: at, kind: PointerDeviceKind.touch));
      void touchUp(int id, Offset at) => g.pointerEvent(PointerUpEvent(pointer: id, position: at, kind: PointerDeviceKind.touch));
      const stick = Offset(844 * 0.2, 390 * 0.7);
      touchDown(1, stick);
      touchMove(1, stick + const Offset(45, 0)); // right
      touchDown(2, l.block);
      touchDown(3, l.attack);
      go(g, dt);
      expect((input.right, input.block), (true, true));
      knockOutAndGetUp(g);
      expect((input.right, input.block, input.attack, input.attackPressed), (true, true, false, false));
      touchUp(2, l.block);
      go(g, dt);
      expect((input.right, input.block, input.attack), (true, false, false));
      touchUp(3, l.attack);
      // The end of the warm-up: still walking right; the stick let go just after, and it stops.
      toTheRealFight(g);
      expect(input.right, isTrue);
      touchUp(1, stick + const Offset(45, 0));
      go(g, dt);
      expect(input.right, isFalse);
    });
  });

  group('fights 1 to 3: the CPU\'s dash never shoves', () {
    /// The CPU dashes into player 1 (a dash pressed for it, facing them); true: player 1 was shoved.
    bool cpuDashShoves(MatchController m) {
      m.labSetCpuFrozen(false); // (frozen, its keys are let go every frame)
      final p1 = m.p1, cpu = m.p2;
      cpu
        ..position.x = p1.position.x + 90
        ..facingRight = false
        ..input.dashPressed = true;
      var shoved = false;
      run(m, 0.5, each: () => shoved |= p1.isShoved);
      return shoved;
    }

    /// Player 1 dashes into the CPU; true: it was shoved.
    bool playerDashShoves(MatchController m) {
      m.labSetCpuFrozen(true);
      final p1 = m.p1, cpu = m.p2;
      p1
        ..facingRight = true
        ..input.dashPressed = true;
      cpu.position.x = p1.position.x + 90;
      var shoved = false;
      run(m, 0.5, each: () => shoved |= cpu.isShoved);
      return shoved;
    }

    for (final opponent in [1, 2, 3]) {
      test('fight $opponent${opponent == 1 ? ' (the warm-up and after it)' : ''}: no shove by the CPU; the player still shoves it', () {
        final m = fight(opponent: opponent);
        expect(m.p2.dashShovesNot, isTrue);
        expect(playerDashShoves(m), isTrue);
        run(m, 1);
        expect(cpuDashShoves(m), isFalse);
        if (opponent == 1) {
          for (var t = 0.0; m.inWarmUp && t < 40; t += dt) {
            m.update(dt);
          }
          run(m, MatchController.countdownTime / 2 + dt);
          expect(m.phase, MatchPhase.fighting);
          expect(cpuDashShoves(m), isFalse, reason: 'after the warm-up');
        }
      });
    }

    test('from fight 4, and in 2 PLAYERS, a dash shoves as usual', () {
      final m = fight(opponent: 4);
      expect(m.p2.dashShovesNot, isFalse);
      expect(cpuDashShoves(m), isTrue);
      final two = fight(opponent: 2)..labStartMatch(GameMode.twoPlayer);
      run(two, MatchController.countdownTime + dt);
      expect(two.p2.dashShovesNot, isFalse);
      expect(cpuDashShoves(two), isTrue);
    });
  });

  group('the warm-up: where a fighter gets up', () {
    Mine mineAt(MatchController m, double x) => Mine.placedBy(m.p2)
      ..x = x
      ..age = Mine.armTime + 1; // (armed)

    test('outside every mine\'s trigger area, away from gasoline; nothing goes off', () {
      final m = fight();
      final p1 = m.p1, cpu = m.p2;
      m.labSetCpuFrozen(true);
      cpu.position.x = p1.startX + 700; // (far: player 1 would get up at their own start)
      // A mine just inside the trigger area of a fighter standing at their start (its blast circle plus half a body).
      final mine = mineAt(m, p1.startX + Mine.triggerHalfWidth(p1) - 10);
      m.mines.add(mine);
      p1.takeHit(cause: KoCause.airStrike);
      run(m, EasyFights.getUpTime + dt);
      expect(p1.state, FighterState.idle);
      expect((p1.position.x - mine.x).abs(), greaterThanOrEqualTo(Mine.triggerHalfWidth(p1) + EasyFights.getUpMineKeep));
      run(m, 1);
      expect(m.mines, [mine], reason: 'not set off');
      expect(p1.state, isNot(FighterState.defeated));
      // Gasoline at their start: up away from it.
      m.mines.clear();
      final x = p1.position.x;
      p1.position.x = p1.startX;
      m.trails.add(GasTrail.pouredBy(p1));
      p1.position.x = x;
      p1.takeHit(cause: KoCause.airStrike);
      run(m, EasyFights.getUpTime + dt);
      final gas = m.trails.single.segments.single;
      expect(p1.position.x, anyOf(lessThan(gas.left - EasyFights.getUpHazardKeep), greaterThan(gas.right + EasyFights.getUpHazardKeep)));
    });

    test('nowhere safe: the mines and gasoline in the way are cleared, nothing goes off', () {
      final m = fight();
      final p1 = m.p1, cpu = m.p2, layout = p1.arena;
      m.labSetCpuFrozen(true);
      cpu.position.x = layout.maxX - 100;
      for (var x = layout.minX; x <= layout.maxX; x += 150) {
        m.mines.add(mineAt(m, x));
      }
      final x = p1.position.x;
      p1.position.x = p1.startX;
      m.trails.add(GasTrail.pouredBy(p1));
      p1.position.x = x;
      final before = m.mines.length;
      p1.takeHit(cause: KoCause.airStrike);
      run(m, EasyFights.getUpTime + dt);
      expect(p1.state, FighterState.idle);
      expect(m.mines.length, lessThan(before), reason: 'some cleared');
      expect(m.mines.where((mine) => mine.reaches(p1.body)), isEmpty);
      for (final t in m.trails) {
        for (final s in t.segments) {
          expect(p1.position.x, anyOf(lessThan(s.left - EasyFights.getUpHazardKeep), greaterThan(s.right + EasyFights.getUpHazardKeep)));
        }
      }
      final left = m.mines.length;
      run(m, 1);
      expect((m.mines.length, p1.state == FighterState.defeated), (left, false), reason: 'nothing went off');
    });
  });

  test('the warm-up: a broken booth is whole again 3 s after it broke; after the warm-up it stays broken', () {
    final m = fight();
    final s = m.stations.all.single;
    m.labSetCpuFrozen(true);
    m.stations.strike(s, Stations.strikesToBreak);
    expect(s.broken, isTrue);
    run(m, EasyFights.warmUpRecharge - 0.1);
    expect(s.broken, isTrue);
    run(m, 0.2);
    expect((s.broken, s.strikes, s.ready), (false, 0, true));
    // With someone inside: they are knocked out (it doesn't count), and it is whole again as soon.
    expect(m.stations.labEnter(m.p1, StationKind.missile), isTrue);
    m.stations.strike(s, Stations.strikesToBreak);
    expect((s.broken, m.p1.state), (true, FighterState.defeated));
    run(m, EasyFights.warmUpRecharge + 0.1);
    expect((s.broken, s.ready), (false, true));
    // After the warm-up: broken for the rest of the round, as usual.
    for (var t = 0.0; m.inWarmUp && t < 40; t += dt) {
      m.update(dt);
    }
    run(m, MatchController.countdownTime / 2 + dt);
    expect(m.stations.repairs, isFalse);
    m.stations.strike(s, Stations.strikesToBreak);
    run(m, 10);
    expect(s.broken, isTrue);
    // Fight 2: the same.
    final two = fight(opponent: 2)..labSetCpuFrozen(true);
    final s2 = two.stations.all.single;
    two.stations.strike(s2, Stations.strikesToBreak);
    run(two, 10);
    expect(s2.broken, isTrue);
  });
}

void go(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    g.update(dt);
  }
}
