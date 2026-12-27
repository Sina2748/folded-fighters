import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arenas.dart';
import 'package:reflex_fighters/game/controls.dart';
import 'package:reflex_fighters/game/cpu.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';

// 1 PLAYER: the first three fights of every run are in easy arenas (the next three of a list shuffled once, round and
// round), then the run carries on through the page's shuffled list after the last normal arena played.

const dt = 1 / 60;
const easyCount = MatchController.easyFirstFights;

/// A match like the game's: the playable arenas shuffled, the easy ones shuffled too, the arenas looping.
MatchController game(int seed) {
  Fighter make(bool right) => Fighter(
      color: const Color(0xFF000000), input: PlayerInput(), facingRight: right, startPosition: Vector2(0, Arena.desk.floorY), arena: Arena.desk.layout);
  return MatchController(make(true), make(false),
      random: Random(seed), cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(seed + 1)), p1Cpu: CpuBrain(CpuLevel.forOpponent(1), random: Random(seed + 2)))
    ..arenas = Arenas.shuffled(Random(seed + 10))
    ..easyArenas = Arenas.shuffled(Random(seed + 20), from: Arenas.easy)
    ..useArenas();
}

/// This opponent beaten: wait for the next one's round to start.
void win(MatchController m) {
  final rounds = m.roundsStarted;
  m.labEndRound(1);
  for (var t = 0.0; t < 3 && m.roundsStarted == rounds; t += dt) {
    m.update(dt);
  }
}

/// Lost to this opponent: wait for the run-over screen.
void lose(MatchController m) {
  m.p1.takeHit();
  for (var t = 0.0; t < 10 && m.phase != MatchPhase.matchOver; t += dt) {
    m.update(dt);
  }
  expect(m.phase, MatchPhase.matchOver);
}

/// Play a run that reaches opponent [length] (beating the ones before), checking that [MatchController.upcomingArena]
/// was each next arena; the arenas fought in, opponent 1 first.
List<Arena> playRun(MatchController m, int length, {required bool first}) {
  first ? m.start(GameMode.survival) : m.restart();
  final seen = [m.arena!];
  while (seen.length < length) {
    final upcoming = m.upcomingArena;
    win(m);
    expect(m.arena, upcoming, reason: 'opponent ${seen.length + 1}: the arena whose song was loaded early');
    seen.add(m.arena!);
  }
  lose(m);
  return seen;
}

void main() {
  test('many runs of different lengths: points 1 to 5', () {
    for (final seed in [1, 2, 3, 4]) {
      final m = game(seed), rng = Random(seed * 7), all = m.arenas, easy = m.easyArenas;
      var easyAt = 0; // where the next run's easy arenas start
      int? normalAt; // where the next normal arena should be looked for (unknown before the first one)
      for (var r = 0; r < 60; r++) {
        final length = 1 + rng.nextInt(r % 5 == 0 ? 2 * all.length ~/ 3 : 9); // short runs, some long ones
        final seen = playRun(m, length, first: r == 0);
        final why = 'seed $seed, run ${r + 1} ($length fights)';
        // 1, 2: the first three are the next three easy arenas.
        final runEasy = [for (var i = 0; i < easyCount; i++) easy[(easyAt + i) % easy.length]];
        expect(seen.take(easyCount), runEasy.take(seen.length), reason: why);
        easyAt = (easyAt + easyCount) % easy.length;
        if (seen.length <= easyCount) continue; // (no normal arena used up)
        final normal = seen.sublist(easyCount);
        // 4: fights 4 and 5 never repeat one of the run's easy arenas; 3 and 4 never share a song.
        for (final a in normal.take(2)) {
          expect(runEasy, isNot(contains(a)), reason: '$why: ${a.id} again');
        }
        expect(normal.first.themeId, isNot(seen[easyCount - 1].themeId), reason: '$why: 3 and 4 the same song');
        // 3, 1: from fight 4 the run goes through the list one by one, from just after the last normal arena played;
        // only arenas point 4 rules out are skipped.
        var at = normalAt ?? all.indexOf(normal.first);
        for (final (i, a) in normal.indexed) {
          while (all[at % all.length] != a) {
            final skipped = all[at % all.length];
            final allowed = i < 2 && (runEasy.contains(skipped) || (i == 0 && skipped.themeId == seen[easyCount - 1].themeId));
            expect(allowed, isTrue, reason: '$why: fight ${easyCount + 1 + i} skipped ${skipped.id} for ${a.id}');
            at++;
          }
          at++;
        }
        normalAt = at % all.length;
      }
    }
  });

  test('2 PLAYERS and the demo still go through the whole list (easy or not) one by one', () {
    final m = game(5)..start(GameMode.twoPlayer);
    final seen = [m.arena!];
    for (var i = 0; i < 8; i++) {
      win(m);
      if (m.phase == MatchPhase.matchOver) m.restart();
      seen.add(m.arena!);
    }
    final from = m.arenas.indexOf(seen.first);
    expect(seen, [for (var i = 0; i < seen.length; i++) m.arenas[(from + i) % m.arenas.length]]);
  });

  test('SIMPLE FIGHTS: every fight in its own easy list, one by one from where the last run ended, as before', () {
    final m = game(6)
      ..simpleFights = true
      ..arenas = Arenas.shuffled(Random(60), from: Arenas.easy);
    final first = playRun(m, 6, first: true), second = playRun(m, 4, first: false);
    final list = m.arenas, from = list.indexOf(first.first);
    expect([...first, ...second], [for (var i = 0; i < 10; i++) list[(from + i) % list.length]]);
  });

  test('SIMPLE FIGHTS switched on or off in the middle of a run: from the next round, never a crash', () {
    final m = game(7)..start(GameMode.survival);
    win(m); // opponent 2
    m
      ..simpleFights = true
      ..arenas = Arenas.shuffled(Random(70), from: Arenas.easy); // (as the game does)
    final upcoming = m.upcomingArena;
    win(m); // opponent 3
    expect(m.arena, upcoming);
    expect(m.arenas, contains(m.arena));
    for (var i = 0; i < 4; i++) {
      win(m);
      expect(m.arenas, contains(m.arena));
    }
    m
      ..simpleFights = false
      ..arenas = Arenas.shuffled(Random(71));
    for (var i = 0; i < 4; i++) {
      final next = m.upcomingArena;
      win(m);
      expect(m.arena, next);
    }
    lose(m);
    m.restart(); // a new run: easy fights first again
    expect(m.easyArenas, contains(m.arena));
  });

  test('a pinned arena still wins in every fight; unpinned, the run goes on as planned', () {
    final m = game(8), pinned = Arenas.byId('ironlace');
    expect(m.setArena(pinned), isTrue);
    m.start(GameMode.survival);
    for (var i = 0; i < 5; i++) {
      expect((m.arena, m.upcomingArena), (pinned, pinned));
      win(m);
    }
    m.unpinArena();
    final next = m.upcomingArena;
    expect(next, isNot(pinned));
    win(m);
    expect(m.arena, next);
  });

  group('the easy fights have no stations', () {
    final withStations = [for (final a in Arenas.easy) if (a.layout.stations.isNotEmpty) a];

    /// Every item drops with the arena's own weight (not SIMPLE FIGHTS' none).
    void expectNormalItems(MatchController m, String why) {
      for (final item in m.items) {
        expect(item.dropWeight, m.arena!.itemWeight(item.kind), reason: '$why: ${item.kind}');
      }
      expect([for (final i in m.items) i.dropWeight], contains(greaterThan(0)), reason: '$why: items fall');
    }

    test('1, 2: opponents 1 to 3 in their easy arena without its station; the items fall with their normal weights', () {
      expect(withStations.length, greaterThanOrEqualTo(10), reason: 'most easy arenas have a station');
      for (final seed in [1, 2, 3]) {
        final m = game(seed)..easyArenas = withStations;
        m.start(GameMode.survival);
        for (var i = 1; i <= easyCount; i++) {
          expect(m.arena!.layout.stations, isNotEmpty, reason: 'seed $seed, opponent $i (the arena data keeps it)');
          expect(m.stations.all, isEmpty, reason: 'seed $seed, opponent $i');
          expectNormalItems(m, 'seed $seed, opponent $i');
          win(m);
        }
        expect(m.stations.all, hasLength(m.arena!.layout.stations.length), reason: 'seed $seed, opponent 4: stations back');
        expectNormalItems(m, 'seed $seed, opponent 4');
      }
      expect(Arenas.easy.map((a) => a.id), ['dragonwall', 'sandcastle', 'clayarmy', 'whitecaldera', 'forestofcolumns', 'foggate', 'ravensbridge', 'valleyofthemoon', 'ovalplaza', 'sunrisecrater', 'thatchedvalley', 'twelveroads']);
    });

    test('3: the very same arena right after an easy fight has its station: opponent 4, 2 PLAYERS, PARTY and the demo', () {
      final a = withStations.first;
      MatchController afterEasy() {
        final m = game(4)
          ..easyArenas = [a]
          ..arenas = [a]; // (one arena: every fight in it)
        m.start(GameMode.survival);
        expect(m.arena, a);
        expect(m.stations.all, isEmpty);
        return m;
      }

      final m = afterEasy();
      for (var i = 0; i < easyCount; i++) {
        win(m);
      }
      expect(m.arena, a, reason: 'opponent 4 in the same arena (nothing else to go to)');
      expect(m.stations.all, hasLength(a.layout.stations.length));

      for (final (name, go) in [
        ('2 PLAYERS', (MatchController m) => m.start(GameMode.twoPlayer)),
        ('PARTY', (MatchController m) => m.startParty([m.p1, m.p2])),
        ('the demo', (MatchController m) => m.startDemo()),
      ]) {
        final m = afterEasy();
        lose(m); // lost to opponent 1, in the easy arena without its station
        m.labGoToTitle();
        go(m);
        expect(m.arena, a, reason: name);
        expect(m.stations.all, hasLength(a.layout.stations.length), reason: '$name: its station is back');
      }
    });

    test('4: in an easy fight the CPU never walks to or waits for a station: it comes for the player and wins the round', () {
      for (final a in withStations.take(6)) {
        final m = game(5)..easyArenas = [a];
        m.start(GameMode.survival);
        for (var t = 0.0; t < 60 && m.phase != MatchPhase.roundOver && m.phase != MatchPhase.matchOver; t += dt) {
          m.update(dt);
          expect(m.p2.inStation, isNull, reason: a.id);
        }
        expect(m.p1.state, FighterState.defeated, reason: '${a.id}: the CPU fought (player 1 stood still)');
      }
    });

    test('5: a pinned arena keeps its station in the easy fights; SIMPLE FIGHTS as before (no stations, no items)', () {
      final a = withStations.first, m = game(6);
      expect(m.setArena(a), isTrue);
      m.start(GameMode.survival);
      for (var i = 1; i <= easyCount; i++) {
        expect((m.arena, m.stations.all.length), (a, a.layout.stations.length), reason: 'pinned, opponent $i');
        win(m);
      }

      final simple = game(7)
        ..simpleFights = true
        ..arenas = withStations;
      simple.start(GameMode.survival);
      for (var i = 1; i <= easyCount + 3; i++) {
        expect(simple.stations.all, isEmpty, reason: 'SIMPLE FIGHTS, opponent $i');
        expect([for (final item in simple.items) item.dropWeight], everyElement(0), reason: 'SIMPLE FIGHTS, opponent $i');
        win(simple);
      }
    });
  });
}
