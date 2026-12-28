import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arenas.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/first_match_keys.dart';
import 'package:reflex_fighters/game/gamepad.dart';
import 'package:reflex_fighters/game/key_chips.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/menu_pointer.dart';
import 'package:reflex_fighters/game/screens.dart';
import 'package:reflex_fighters/game/sounds.dart';
import 'package:reflex_fighters/game/ui_text.dart';

// New players' keys: in the first round of the first match after the page opens, a row of key chips for each human
// player in the floor band, on their side (move, jump, attack, block, dash), from the countdown until 4 s into the
// fight, then fading. Never on touch, in the demo, in PARTY 2-4, in later rounds or in a later match.

const dt = 1 / 60;

FighterGame newGame() => FighterGame(sounds: Sounds(player: (_, _) async {}, loader: (_) async {}));
FighterGame padGame() => FighterGame(
      sounds: Sounds(player: (_, _) async {}, loader: (_) async {}),
      gamepads: Gamepads(reader: () => const [PadSnapshot(index: 0, buttons: [false], id: 'Xbox Wireless Controller')]),
    );

/// What a row says: its chips and words in order ("[A] [D] move [W] jump"...).
String said(KeyRow r) => [for (final g in r.groups) ...g.$1.map((p) => '$p')].join(' ');

void start(FighterGame g, GameMode mode) {
  g.match.labStartMatch(mode);
  g.flow.labFollowMatch();
  g.update(dt);
}

void run(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds; t += dt) {
    g.update(dt);
  }
}

Future<void> loadFont(String family, String file) async {
  final font = FontLoader(family)..addFont(File(file).readAsBytes().then(ByteData.sublistView));
  await font.load();
}

void main() {
  testWithGame<FighterGame>('1 PLAYER, keys: player 1\'s row on the left through the countdown and 4 s of the fight, then it fades out', newGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    // Nobody plays player 1 here, so nothing may end the round before the row has faded: the CPU stands still, and
    // SIMPLE FIGHTS (set up the way the game does it: the easy arenas only) keeps the falling items and the stations
    // out and the arena easy (no pits, sea, spikes, fans or springs). Without this the CPU knocked player 1 out in
    // time in about 1 run in 14.
    g.match.labSetCpuFrozen(true);
    g.match
      ..simpleFights = true
      ..arenas = Arenas.easy;
    start(g, GameMode.survival);
    expect(g.match.phase, MatchPhase.countdown);
    expect(Arenas.isEasy(g.match.arena!), isTrue);
    expect(g.match.items.every((item) => item.dropWeight == 0), isTrue);
    expect(g.match.stations.all, isEmpty);
    final rows = g.firstMatchKeys;
    expect(rows, hasLength(1));
    final r = rows.single;
    expect((r.player, r.x, r.pad), (1, FirstMatchKeys.sideX, null));
    expect(said(r), '[A] [D] move [W] jump [F] attack [G] block [H] dash [Esc] pause');
    expect(r.groups.every((gr) => gr.$2 == FighterGame.blue), isTrue);
    expect(g.firstMatchKeysOpacity, 1);
    for (var t = 0.0; t < 10 && g.match.phase == MatchPhase.countdown; t += dt) {
      g.update(dt);
      expect(g.firstMatchKeysOpacity, 1);
    }
    expect(g.match.phase, MatchPhase.fighting);
    run(g, FirstMatchKeys.showFor - 0.2);
    expect(g.firstMatchKeysOpacity, 1);
    run(g, 0.2 + FirstMatchKeys.fadeTime / 2);
    expect(g.firstMatchKeysOpacity, inExclusiveRange(0, 1)); // fading
    run(g, FirstMatchKeys.fadeTime);
    expect(g.firstMatchKeysOpacity, 0);
  });

  testWithGame<FighterGame>('2 PLAYERS: each player\'s own keys, Prism\'s on the left in blue, Ember\'s on the right in orange (the same labels as How to Play)', newGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    g.match.cpuPlaysP2 = false;
    start(g, GameMode.twoPlayer);
    final rows = g.firstMatchKeys;
    expect([for (final r in rows) r.player], [1, 2]);
    expect(said(rows[0]), '[A] [D] move [W] jump [F] attack [G] block [H] dash'); // (no pause in the rows...)
    expect(said(rows[1]), '[Arrows] move [Up] jump [,] [1] attack [.] [2] block [/] [3] dash');
    // ...but once, between them: Esc (both play with keys), in the middle of the gap.
    final pause = g.firstMatchPause!;
    expect(pause.parts, [(button: 'Esc', pad: null)]);
    final leftEnd = rows[0].x + FirstMatchKeys.stripWidth(rows[0].groups, null) / 2;
    final rightStart = rows[1].x - FirstMatchKeys.stripWidth(rows[1].groups, null) / 2;
    expect(pause.x, closeTo((leftEnd + rightStart) / 2, 1e-9));
    expect(rows[0].x - FirstMatchKeys.stripWidth(rows[0].groups, null) / 2, closeTo(FirstMatchKeys.edge, 1e-9));
    expect(rows[1].x + FirstMatchKeys.stripWidth(rows[1].groups, null) / 2, closeTo(1280 - FirstMatchKeys.edge, 1e-9));
    expect(rows[1].groups.every((gr) => gr.$2 == FighterGame.orange), isTrue);
    // The next match: nothing.
    g.match.labGoToTitle();
    start(g, GameMode.twoPlayer);
    expect(g.firstMatchKeys, isEmpty);
  });

  testWithGame<FighterGame>('a vs-CPU first match: only the human player\'s row', newGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    g.match.cpuPlaysP2 = true;
    start(g, GameMode.twoPlayer);
    expect([for (final r in g.firstMatchKeys) r.player], [1]);
    expect(said(g.firstMatchKeys.single), endsWith('[Esc] pause')); // (one human player: pause in the row)
    expect(g.firstMatchKeys.single.x, FirstMatchKeys.sideX);
    expect(g.firstMatchPause, isNull);
  });

  testWithGame<FighterGame>('with a controller: its buttons, in its own labels', padGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.pad;
    start(g, GameMode.survival);
    final r = g.firstMatchKeys.single;
    expect(r.pad, PadStyle.xbox);
    expect(said(r), '[stick] move [Cross] jump [Square] attack [R1] block [Circle] dash [Options] pause'); // (drawn as A, X, RB, B, Menu)
  });

  testWithGame<FighterGame>('2 PLAYERS, one on the keys and one with a controller: pause once, both buttons (Esc / Menu)', padGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    g.match.cpuPlaysP2 = false;
    start(g, GameMode.twoPlayer);
    final rows = g.firstMatchKeys;
    expect([for (final r in rows) r.pad], containsAll([null, PadStyle.xbox]));
    expect(rows.every((r) => !said(r).contains('pause')), isTrue);
    expect(g.firstMatchPause!.parts, [(button: 'Esc', pad: null), (button: 'Options', pad: PadStyle.xbox)]); // (drawn "Esc / ☰ Menu pause")
  });

  testWithGame<FighterGame>('only the first round: not in round 2, nor in the next match', newGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    start(g, GameMode.survival);
    expect(g.firstMatchKeys, isNotEmpty);
    g.match.labEndRound(1);
    run(g, 6);
    expect(g.match.round, 2);
    expect(g.firstMatchKeys, isEmpty);
    g.match.labGoToTitle();
    start(g, GameMode.survival);
    expect(g.match.round, 1);
    expect(g.firstMatchKeys, isEmpty); // (the second match)
  });

  testWithGame<FighterGame>('never in the demo (and the demo does not use up the first match), on touch, or in PARTY 2-4', newGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    g.flow.labShow(Screen.title);
    for (var t = 0.0; t < 120 && !g.flow.demoRunning; t += dt) {
      g.update(dt);
    }
    expect(g.flow.demoRunning, isTrue);
    for (var t = 0.0; t < 30; t += dt) {
      g.update(dt);
      expect(g.firstMatchKeys, isEmpty);
    }
    // Touch: nothing (the buttons are on the screen); the same match with keys shows it.
    g.lastInput = InputKind.touch;
    start(g, GameMode.survival);
    expect(g.match.playerMatchesBegun, 1);
    expect(g.firstMatchKeys, isEmpty);
    g.lastInput = InputKind.keys;
    expect(g.firstMatchKeys, isNotEmpty);
  });

  testWithGame<FighterGame>('PARTY 2-4 as the first match: nothing', newGame, (g) async {
    await g.ready();
    g.lastInput = InputKind.keys;
    g.flow.labPartyTest();
    g.update(dt);
    expect(g.match.mode, GameMode.party);
    expect(g.firstMatchKeys, isEmpty);
  });

  test('the hints fit with a clear margin at both edges: one row alone, or two rows with the pause between them, any devices', () async {
    await loadFont(UiText.fontFamily, 'assets/fonts/Fredoka-Variable.ttf');
    expect(FirstMatchKeys.size, 16);
    const margin = 24.0; // (at least this clear at each screen edge, and between the strips)
    KeyRow r(int player, PadStyle? pad, {bool pause = false}) => (
          player: player,
          groups: FirstMatchKeys.row(FighterGame.blue, keys: pad != null ? null : (m) => player == 1 ? m.p1 : m.p2, pause: pause),
          pad: pad,
          x: FirstMatchKeys.xFor(player),
        );
    double w(KeyRow row) => FirstMatchKeys.stripWidth(row.groups, row.pad);
    // One human player (1 PLAYER, or against the CPU: always player 1, the CPU plays player 2): pause at the end of
    // its row, inside its own half.
    for (final pad in [null, ...PadStyle.values]) {
      for (final player in [1]) {
        final row = r(player, pad, pause: true);
        final half = player == 1 ? const (0.0, 640.0) : const (640.0, 1280.0);
        expect(row.x - w(row) / 2, greaterThan(half.$1 + margin), reason: 'player $player, $pad');
        expect(row.x + w(row) / 2, lessThan(half.$2 - margin), reason: 'player $player, $pad');
        expect(w(row), greaterThan(300), reason: 'measured in the real font');
      }
    }
    // Two: every mix of keys and controllers, the widest first (the arrows' row).
    for (final p1 in [null, ...PadStyle.values]) {
      for (final p2 in [null, ...PadStyle.values]) {
        final (rows, pause) = FirstMatchKeys.spread([r(1, p1), r(2, p2)]);
        final left = rows[0].x - w(rows[0]) / 2, leftEnd = rows[0].x + w(rows[0]) / 2;
        final rightStart = rows[1].x - w(rows[1]) / 2, right = rows[1].x + w(rows[1]) / 2;
        final pw = FirstMatchKeys.pauseWidth(pause.parts);
        expect(left, greaterThanOrEqualTo(margin), reason: '$p1 + $p2');
        expect(right, lessThanOrEqualTo(1280 - margin), reason: '$p1 + $p2');
        expect(pause.x - pw / 2 - leftEnd, greaterThanOrEqualTo(12), reason: '$p1 + $p2: pause clear of the left row');
        expect(rightStart - (pause.x + pw / 2), greaterThanOrEqualTo(12), reason: '$p1 + $p2: pause clear of the right row');
        expect(pause.parts.length, p1 == p2 ? 1 : 2, reason: '$p1 + $p2: each device\'s button once');
      }
    }
    // In the floor band, under the fighters' feet, over the corner labels; far below the timer at the top.
    final h = KeyChips.chipHeight(FirstMatchKeys.size) + 2 * FirstMatchKeys.backPadY;
    expect(FirstMatchKeys.y + h / 2, lessThan(FighterGame.arenaHeight - 24));
    expect(FirstMatchKeys.y - h / 2, greaterThan(640));
  });

  test('the opacity: whole through the countdown and for 4 s of the fight, fading, then gone; nothing between rounds', () {
    double o(double age) => FirstMatchKeys.opacity(countdown: false, fighting: true, fightAge: age);
    expect(FirstMatchKeys.opacity(countdown: true, fighting: false, fightAge: 0), 1);
    expect((o(0), o(4)), (1, 1));
    expect(o(4.25), closeTo(0.5, 1e-9));
    expect(o(4.5), 0);
    expect(FirstMatchKeys.opacity(countdown: false, fighting: false, fightAge: 0), 0);
  });
}
