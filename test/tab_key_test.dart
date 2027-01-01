import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show KeyEventResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/screens.dart';
import 'package:reflex_fighters/game/sounds.dart';

// Tab does nothing in the game: no controls box, no pause, nothing for the fighters, and the game keeps the key
// (it reports it handled, so Flutter doesn't move the keyboard focus on to the next thing on the page).

const dt = 1 / 60;

FighterGame newGame() => FighterGame(sounds: Sounds(player: (_, _) async {}, loader: (_) async {}));

const _down = KeyDownEvent(physicalKey: PhysicalKeyboardKey.tab, logicalKey: LogicalKeyboardKey.tab, timeStamp: Duration.zero);
const _up = KeyUpEvent(physicalKey: PhysicalKeyboardKey.tab, logicalKey: LogicalKeyboardKey.tab, timeStamp: Duration.zero);

/// Tab pressed and let go: what the game said for each.
(KeyEventResult, KeyEventResult) tab(FighterGame g) => (g.onKeyEvent(_down, {LogicalKeyboardKey.tab}), g.onKeyEvent(_up, {}));

void run(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    g.update(dt);
  }
}

void main() {
  testWithGame<FighterGame>('during a fight Tab does nothing: no box, no pause, no move, the round goes on; the game keeps the key', newGame, (g) async {
    await g.ready();
    g.match.easyFightRules = false; // (no warm-up, whose clock doesn't run: 1 PLAYER's first fights are easier, see easy_fights_test.dart)
    for (final mode in [GameMode.survival, GameMode.twoPlayer]) {
      g.match.labSetCpuFrozen(true); // (nobody plays: nothing may end the round meanwhile)
      g.match.labStartMatch(mode);
      g.flow.labFollowMatch();
      run(g, MatchController.countdownTime + 0.2);
      expect(g.match.phase, MatchPhase.fighting, reason: mode.name);
      final timeLeft = g.match.roundTimeLeft, at = (g.p1.position.x, g.p2.position.x);
      expect(tab(g), (KeyEventResult.handled, KeyEventResult.handled), reason: '${mode.name}: the focus stays on the game');
      g.update(dt);
      expect((g.flow.screen, g.flow.frozen, g.flow.fightersListen), (Screen.playing, false, true), reason: mode.name);
      expect((g.p1.state.name, g.p1.attackPhase, g.p1Input.attackPressed, g.p1Input.dashPressed, g.p1Input.jumpPressed), ('idle', null, false, false, false), reason: mode.name);
      expect((g.p1.position.x, g.p2.position.x), at, reason: '${mode.name}: nobody moved');
      run(g, 1);
      expect(g.match.roundTimeLeft, lessThan(timeLeft), reason: '${mode.name}: the round goes on');
      g.flow.labShow(Screen.title);
    }
  });

  testWithGame<FighterGame>('on every other screen Tab does nothing either, and the game keeps the key', newGame, (g) async {
    await g.ready();
    void check(String name, void Function() go) {
      go();
      run(g, 0.5);
      final screen = g.flow.screen, choice = (g.flow.menuChoice, g.flow.pauseChoice, g.flow.howToPage);
      expect(tab(g), (KeyEventResult.handled, KeyEventResult.handled), reason: name);
      g.update(dt);
      expect((g.flow.screen, (g.flow.menuChoice, g.flow.pauseChoice, g.flow.howToPage)), (screen, choice), reason: name);
    }

    check('title', () => g.flow.labShow(Screen.title));
    check('main menu', () => g.flow.labShow(Screen.mainMenu));
    check('how to play', () => g.flow.labShow(Screen.howToPlay));
    check('high scores', () => g.flow.labShow(Screen.leaderboard));
    check('settings', () => g.flow.openSettings());
    check('party', () => g.flow.labShow(Screen.join));
    check('pause', g.flow.labPause);
    check('how to play over pause', () {
      g.flow.labPause();
      g.flow.openHowTo(from: Screen.paused);
    });
    check('results', () {
      g.match.labWinnerScreen(1);
      g.flow.labFollowMatch();
    });
    expect(g.flow.screen, Screen.results);
  });
}
