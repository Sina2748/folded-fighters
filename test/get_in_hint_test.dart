import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arena.dart';
import 'package:reflex_fighters/game/arenas.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/gamepad.dart';
import 'package:reflex_fighters/game/get_in_hint.dart';
import 'package:reflex_fighters/game/leaderboard.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/menu_pointer.dart' show InputKind;
import 'package:reflex_fighters/game/screens.dart';
import 'package:reflex_fighters/game/sounds.dart';
import 'package:reflex_fighters/game/stations.dart';

// How to get into a station: over a ready booth, the key chip of each human player in front who could get in now, then
// in the middle of "HOLD ... TO GET IN"; the same size on screen at every zoom; gone after two times in.

const dt = 1 / 60;

final padButtons = List<bool>.filled(18, false);
var padPlugged = false;

FighterGame newGame() {
  padPlugged = false;
  padButtons.fillRange(0, 18, false);
  return FighterGame(
      sounds: Sounds(player: (_, _) async {}, loader: (_) async {}),
      store: MemoryScoreStore(),
      gamepads: Gamepads(reader: () => padPlugged ? [PadSnapshot(index: 0, buttons: [...padButtons], axes: const [0, 0, 0, 0])] : const []));
}

void run(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    g.update(dt);
  }
}

/// A playable arena with a station standing on the floor, and that station.
final Arena arena = Arenas.playable.firstWhere((a) => a.layout.stations.any((s) => s.height == 0));
final Station booth = arena.layout.stations.firstWhere((s) => s.height == 0);

/// A match in [mode] in [arena], fighting; the fighters away from the booth.
void fight(FighterGame g, GameMode mode) {
  g.flow.labShow(Screen.mainMenu);
  g.match.setArena(arena);
  g.match.labStartMatch(mode);
  g.flow.labFollowMatch();
  for (var t = 0.0; t < 5 && g.match.phase != MatchPhase.fighting; t += dt) {
    g.update(dt);
  }
  expect(g.match.phase, MatchPhase.fighting);
  for (final f in g.match.fighters) {
    away(g, f);
  }
  g.update(dt);
}

StationState stateOf(FighterGame g) => g.match.stations.all.firstWhere((s) => identical(s.station, booth));

/// Put [f] standing in front of the booth (or [dx] beside its middle).
void toBooth(FighterGame g, Fighter f, {double dx = 0}) {
  f.position
    ..x = booth.x + dx
    ..y = g.floorY;
}

/// Put [f] far from the booth.
void away(FighterGame g, Fighter f) {
  f.position
    ..x = booth.x < arena.width / 2 ? booth.x + 400 + 120 * g.match.playerOf(f) : booth.x - 400 - 120 * g.match.playerOf(f)
    ..y = g.floorY;
}

/// Get [f] into the booth (holding S / Down), out again (holding it once more), and the booth charged again.
void inAndOut(FighterGame g, Fighter f) {
  toBooth(g, f);
  f.input.down = true;
  run(g, Stations.enterHoldTime + 0.1);
  expect(f.inStation, isNotNull);
  f.input.down = false;
  run(g, 0.2);
  f.input.down = true;
  run(g, Stations.exitHoldTime + 0.2);
  f.input.down = false;
  expect(f.inStation, isNull);
  run(g, 0.3);
  stateOf(g).rechargeLeft = 0;
  away(g, f);
  g.update(dt);
}

List<GetInKey>? keysShown(FighterGame g) {
  for (final (s, keys, _) in g.getInHints) {
    if (identical(s.station, booth)) return keys;
  }
  return null;
}

void main() {
  test('the arena used has a station on the floor', () => expect(booth.height, 0));

  testWithGame<FighterGame>('1: in front of a ready booth, free to get in: the hint (the same check as the phone\'s GET IN)', newGame, (g) async {
    await g.ready();
    fight(g, GameMode.twoPlayer);
    expect(keysShown(g), isNull);
    toBooth(g, g.p1);
    run(g, 0.3);
    final s = stateOf(g);
    expect((s.ready, g.p1.canEnterStation, identical(g.match.stations.at(g.p1), s)), (true, true, true));
    expect(keysShown(g), [GetInKey.keysA]);
    expect(GetInHint.parts(GetInHint.code([GetInKey.keysA], PadStyle.playStation)).map((p) => '$p'), ['HOLD', '[S]', 'TO GET IN']);
  });

  testWithGame<FighterGame>('2: each player\'s own key: S, Down, both at one booth in one hint; a controller\'s down button', newGame, (g) async {
    await g.ready();
    fight(g, GameMode.twoPlayer);
    toBooth(g, g.p2);
    run(g, 0.3);
    expect(keysShown(g), [GetInKey.keysB]);
    toBooth(g, g.p1, dx: -20);
    toBooth(g, g.p2, dx: 20);
    run(g, 0.05);
    expect(keysShown(g), [GetInKey.keysA, GetInKey.keysB]);
    expect(g.getInHints, hasLength(1));
    expect([for (final k in GetInKey.values) GetInHint.chipOf(k)], ['S', 'Down', 'Down'], reason: 'Move.getIn\'s keys and button');
    expect(GetInHint.parts(GetInHint.code([GetInKey.keysA, GetInKey.keysB], PadStyle.playStation)).map((p) => '$p'), ['HOLD', '[S]', '[Down]', 'TO GET IN'],
        reason: 'both chips side by side in the middle');
    expect(GetInHint.parts(GetInHint.code([GetInKey.pad], PadStyle.playStation)).map((p) => '$p'), ['HOLD', '[Down]', 'TO GET IN']);

    // 1 PLAYER with a controller pressed last: its down button.
    padPlugged = true;
    fight(g, GameMode.survival);
    padButtons[0] = true;
    g.update(dt);
    padButtons[0] = false;
    g.update(dt);
    expect(g.lastInput, InputKind.pad);
    // (The press was a jump, and the CPU may have hit them: wait until they can get in again, the CPU kept away.)
    for (var t = 0.0; t < 5 && !(g.p1.canEnterStation && identical(g.match.stations.at(g.p1), stateOf(g))); t += dt) {
      away(g, g.p2);
      toBooth(g, g.p1);
      g.update(dt);
    }
    away(g, g.p2);
    toBooth(g, g.p1);
    g.update(dt);
    expect(g.lastInput, InputKind.pad);
    expect(keysShown(g), [GetInKey.pad]);
  });

  testWithGame<FighterGame>('3: the same size on screen at every zoom, above the fighter and the ring\'s place, clear of the top of the screen',
      newGame, (g) async {
    await g.ready();
    fight(g, GameMode.twoPlayer);
    toBooth(g, g.p1);
    run(g, 0.3);
    final s = stateOf(g), r = booth.rect(g.floorY), ring = Offset(r.center.dx, r.top - FighterGame.rechargeRingAbove);
    Size? onScreen;
    for (final zoom in [1.0, 0.75, 0.5]) {
      g.camera.viewfinder.zoom = zoom;
      final hint = g.getInHintRect(s)!;
      final size = hint.size * zoom;
      onScreen ??= size;
      expect(size.width, closeTo(onScreen.width, 0.01), reason: 'zoom $zoom');
      expect(size.height, closeTo(onScreen.height, 0.01), reason: 'zoom $zoom');
      expect(hint.overlaps(g.p1.body), isFalse, reason: 'zoom $zoom: not over the fighter');
      expect(hint.bottom, lessThan(ring.dy - GetInHint.ringRadius), reason: 'zoom $zoom: above the ring');
      expect((hint.top - g.followCamera.visible.top) * zoom, greaterThanOrEqualTo(GetInHint.hudBand - 0.01), reason: 'zoom $zoom: under the top texts');
    }
    expect(onScreen!.height, inInclusiveRange(28, 44), reason: 'small');
    // The widest label (two chips) still small on screen, and its words readable: the same size at every zoom.
    final (_, widest) = GetInHint.label(GetInHint.code([GetInKey.keysA, GetInKey.keysB], PadStyle.playStation));
    expect(widest.width, lessThan(1280 / 3), reason: 'a third of the screen at most (about 225 in the game\'s font)');
    expect(GetInHint.size, greaterThanOrEqualTo(16));
    expect(GetInHint.text.computeLuminance(), greaterThan(GetInHint.back.computeLuminance() + 0.6), reason: 'light text on dark');
    // Pushed down out of the top band when the booth is near the top of the screen.
    final at = GetInHint.at(x: 0, boothTop: 100, headTop: 90, ringY: 52, labelHeight: 36, visibleTop: 0, zoom: 0.5);
    expect(at.dy - 36 / 0.5, closeTo(GetInHint.hudBand / 0.5, 0.01));
  });

  testWithGame<FighterGame>('4: fades in fast; gone on walking away, attacking, getting in, in use, recharging or broken; the bar while held',
      newGame, (g) async {
    await g.ready();
    fight(g, GameMode.twoPlayer);
    toBooth(g, g.p1);
    g.update(dt);
    final first = g.getInHints.single.$3;
    expect(first, inExclusiveRange(0, 1));
    run(g, GetInHint.fadeInTime);
    expect(g.getInHints.single.$3, 1);

    away(g, g.p1);
    g.update(dt);
    expect(g.getInHints, isEmpty, reason: 'walked away');

    toBooth(g, g.p1);
    run(g, 0.2);
    g.p1.input.attackPressed = true;
    g.update(dt);
    g.p1.input.attackPressed = false;
    expect(g.p1.canEnterStation, isFalse);
    expect(g.getInHints, isEmpty, reason: 'attacking');
    run(g, 1);

    toBooth(g, g.p1);
    run(g, 0.2);
    g.p1.input.down = true;
    run(g, Stations.enterHoldTime / 2);
    expect(g.match.stations.enterHeldBy(g.p1), greaterThan(0), reason: 'the bar fills');
    expect(keysShown(g), isNotNull, reason: 'still there while held');
    run(g, Stations.enterHoldTime);
    expect(g.p1.inStation, isNotNull);
    expect(g.getInHints, isEmpty, reason: 'got in');

    toBooth(g, g.p2);
    g.update(dt);
    expect(g.getInHints, isEmpty, reason: 'in use');
    g.p1.input.down = false;
    run(g, 0.2);
    g.p1.input.down = true;
    run(g, Stations.exitHoldTime + 0.2);
    g.p1.input.down = false;
    away(g, g.p1);
    toBooth(g, g.p2);
    run(g, 0.2);
    expect(stateOf(g).rechargeLeft, greaterThan(0));
    expect(g.getInHints, isEmpty, reason: 'recharging');
    stateOf(g).rechargeLeft = 0;
    run(g, 0.2);
    expect(keysShown(g), [GetInKey.keysB]);
    stateOf(g).brokenAge = 0;
    g.update(dt);
    expect(g.getInHints, isEmpty, reason: 'broken');
  });

  testWithGame<FighterGame>('5: never for the CPU, in the title demo, or after a touch', newGame, (g) async {
    await g.ready();
    fight(g, GameMode.survival);
    expect(g.match.isCpu(g.p2), isTrue);
    toBooth(g, g.p2);
    g.p2.input.down = false;
    g.update(dt);
    expect(g.getInHints, isEmpty, reason: 'the CPU');

    away(g, g.p2);
    toBooth(g, g.p1);
    run(g, 0.2);
    expect(keysShown(g), [GetInKey.keysA]);
    final at = g.canvasSize / 2;
    g.pointerEvent(PointerDownEvent(pointer: 1, position: Offset(at.x, at.y), kind: PointerDeviceKind.touch));
    g.pointerEvent(PointerUpEvent(pointer: 1, position: Offset(at.x, at.y), kind: PointerDeviceKind.touch));
    expect(g.lastInput, InputKind.touch);
    g.update(dt);
    expect(g.getInHints, isEmpty, reason: 'after a touch');

    g.lastInput = InputKind.keys;
    g.flow.labShow(Screen.title);
    for (var t = 0.0; t < 5 && g.match.phase != MatchPhase.fighting; t += dt) {
      g.update(dt);
    }
    expect(g.match.demo, isTrue);
    for (var t = 0.0; t < 20; t += dt) {
      for (final s in g.match.stations.all) {
        for (final f in g.match.fighters) {
          if (identical(g.match.stations.at(f), s)) toBooth(g, f, dx: s.station.x - booth.x);
        }
      }
      g.update(dt);
      expect(g.getInHints, isEmpty, reason: 'the demo');
    }
  });

  testWithGame<FighterGame>('6: after two times in, no more hint for that player in this match; the next match brings it back', newGame,
      (g) async {
    await g.ready();
    fight(g, GameMode.twoPlayer);
    for (var i = 0; i < GetInHint.maxGetIns; i++) {
      toBooth(g, g.p1);
      run(g, 0.1);
      expect(keysShown(g), [GetInKey.keysA], reason: 'before time ${i + 1}');
      inAndOut(g, g.p1);
    }
    toBooth(g, g.p1);
    run(g, 0.2);
    expect(g.getInHints, isEmpty, reason: 'player 1: in twice');
    toBooth(g, g.p2, dx: 15);
    run(g, 0.05);
    expect(keysShown(g), [GetInKey.keysB], reason: 'player 2 still sees it');

    fight(g, GameMode.twoPlayer); // a new match
    toBooth(g, g.p1);
    run(g, 0.2);
    expect(keysShown(g), [GetInKey.keysA], reason: 'back in the next match');
  });

  testWithGame<FighterGame>('7: each label is drawn once and kept; no new label for frames, zooms or fades', newGame, (g) async {
    await g.ready();
    fight(g, GameMode.twoPlayer);
    toBooth(g, g.p1);
    run(g, 0.3);
    void frame() {
      final r = PictureRecorder();
      g.render(Canvas(r));
      r.endRecording().dispose();
    }

    frame();
    final made = GetInHint.made;
    for (var i = 0; i < 60; i++) {
      g.camera.viewfinder.zoom = 0.5 + i / 120;
      g.update(dt);
      frame();
    }
    expect(GetInHint.made, made);
    expect(identical(GetInHint.label(GetInHint.code([GetInKey.keysA], PadStyle.playStation)), GetInHint.label(GetInHint.code([GetInKey.keysA], PadStyle.playStation))), isTrue);
  });
}
