import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/easy_fights.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/screens.dart';

import 'gamepad_test.dart' show keyDown, keyUp, newGame;
import 'support/menu_pick.dart';

// 1 PLAYER's warm-up (see EasyFights) is for a new player: it comes in the first run after choosing 1 PLAYER on the
// main menu. Once finished or skipped, runs started again (START AGAIN on GAME OVER or in the pause box) begin with
// the real fight 1. Back to the main menu or the title (the player or the idle timer): the next run has it again.

const dt = 1 / 60;
const enter = LogicalKeyboardKey.enter;

void go(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    g.update(dt);
  }
}

/// From the title (a key press) to the main menu, its key guard over.
void toMenu(FighterGame g) {
  if (g.flow.screen == Screen.title) {
    go(g, ScreenFlow.keyGuardTime + dt); // (the title's key guard too)
    g.flow.handleKey(FlowKey.choose);
  }
  go(g, ScreenFlow.keyGuardTime + dt);
  expect(g.flow.screen, Screen.mainMenu);
}

/// 1 PLAYER chosen on the main menu; its countdown over.
void choose1Player(FighterGame g) {
  pickMenu(g.flow, MenuItem.survival);
  expect((g.flow.screen, g.match.mode), (Screen.playing, GameMode.survival));
  go(g, MatchController.countdownTime + 0.5);
}

/// Fight 1 of a run, just after its countdown: with the warm-up [warmUp], or the real fight; either way at opponent 1,
/// the easy rules, scores at 0.
void expectFight1(FighterGame g, {required bool warmUp}) {
  final m = g.match;
  expect((m.run.opponent, m.run.beaten, m.phase, m.easyFight), (1, 0, MatchPhase.fighting, true));
  expect(m.inWarmUp, warmUp);
  expect(g.canSkipWarmUp, warmUp);
  if (warmUp) {
    expect(m.warmUpLeft, closeTo(EasyFights.warmUpTime - 0.5, 0.05));
    expect(m.roundTimeLeft, MatchController.roundTime, reason: 'the clock waits for the warm-up');
  } else {
    expect(m.warmUpLeft, 0);
    expect(m.roundTimeLeft, lessThan(MatchController.roundTime), reason: 'the 60 s run at once');
    expect((m.itemBoost, m.cpu.warmUp, m.cpu.punchesOnly), (EasyFights.easyItems, false, true), reason: 'still an easy fight');
  }
}

/// Lose the run (the CPU knocks the player out), wait for the GAME OVER screen.
void lose(FighterGame g) {
  g.match.labEndRound(2);
  for (var t = 0.0; t < 10 && g.flow.screen != Screen.results; t += dt) {
    g.update(dt);
  }
  expect((g.flow.screen, g.match.phase), (Screen.results, MatchPhase.matchOver));
}

/// GAME OVER's START AGAIN.
void startAgain(FighterGame g) {
  go(g, ScreenFlow.winnerGuardTime + dt);
  expect(g.flow.resultsChoice, ResultsItem.playAgain);
  g.flow.handleKey(FlowKey.choose);
  expect(g.flow.screen, Screen.playing);
  go(g, MatchController.countdownTime + 0.5);
}

/// The pause box's START AGAIN.
void pauseStartAgain(FighterGame g) {
  g.flow.handleKey(FlowKey.back);
  expect(g.flow.screen, Screen.paused);
  while (g.flow.pauseChoice != PauseItem.restart) {
    g.flow.handleKey(FlowKey.down);
  }
  g.flow.handleKey(FlowKey.choose);
  expect(g.flow.screen, Screen.playing);
  go(g, MatchController.countdownTime + 0.5);
}

void skip(FighterGame g) {
  g.onKeyEvent(keyDown(enter), {enter});
  g.onKeyEvent(keyUp(enter), {});
  expect(g.match.inWarmUp, isFalse);
}

void main() {
  testWithGame<FighterGame>('the first run from the main menu has the warm-up', newGame, (g) async {
    await g.ready();
    toMenu(g);
    choose1Player(g);
    expectFight1(g, warmUp: true);
    expect(g.match.warmUpDone, isFalse);
  });

  testWithGame<FighterGame>('run to its end, then lost: START AGAIN begins with the real fight 1', newGame, (g) async {
    await g.ready();
    toMenu(g);
    choose1Player(g);
    go(g, EasyFights.warmUpTime);
    expect((g.match.inWarmUp, g.match.warmUpDone), (false, true));
    lose(g);
    startAgain(g);
    expectFight1(g, warmUp: false);
    expect(g.match.run.best, 0, reason: 'nothing beaten: the scores stay as they were');
    // And again: still no warm-up.
    lose(g);
    startAgain(g);
    expectFight1(g, warmUp: false);
  });

  testWithGame<FighterGame>('skipped: START AGAIN (GAME OVER or the pause box) begins with the real fight 1', newGame, (g) async {
    await g.ready();
    toMenu(g);
    choose1Player(g);
    skip(g);
    go(g, MatchController.countdownTime / 2 + 0.5);
    lose(g);
    startAgain(g);
    expectFight1(g, warmUp: false);
    pauseStartAgain(g);
    expectFight1(g, warmUp: false);
  });

  testWithGame<FighterGame>('started again in the middle of the warm-up: the warm-up comes again', newGame, (g) async {
    await g.ready();
    toMenu(g);
    choose1Player(g);
    go(g, 5);
    pauseStartAgain(g);
    expectFight1(g, warmUp: true);
    // Lost in the middle of it (the Test Lab can end a round there), then GAME OVER's START AGAIN: again.
    lose(g);
    startAgain(g);
    expectFight1(g, warmUp: true);
  });

  testWithGame<FighterGame>('back through the main menu: the next 1 PLAYER run has the warm-up again', newGame, (g) async {
    await g.ready();
    toMenu(g);
    choose1Player(g);
    skip(g);
    // From the pause box's QUIT TO MENU.
    g.flow.handleKey(FlowKey.back);
    while (g.flow.pauseChoice != PauseItem.mainMenu) {
      g.flow.handleKey(FlowKey.down);
    }
    g.flow.handleKey(FlowKey.choose);
    expect(g.match.warmUpDone, isFalse);
    toMenu(g);
    choose1Player(g);
    expectFight1(g, warmUp: true);
    // From GAME OVER's MAIN MENU.
    skip(g);
    go(g, MatchController.countdownTime / 2 + 0.5);
    lose(g);
    go(g, ScreenFlow.winnerGuardTime + dt);
    g.flow.handleKey(FlowKey.down);
    expect(g.flow.resultsChoice, ResultsItem.mainMenu);
    g.flow.handleKey(FlowKey.choose);
    toMenu(g);
    choose1Player(g);
    expectFight1(g, warmUp: true);
  });

  testWithGame<FighterGame>('back through the idle timer: the next 1 PLAYER run has the warm-up again', newGame, (g) async {
    await g.ready();
    toMenu(g);
    choose1Player(g);
    skip(g);
    go(g, MatchController.countdownTime / 2 + 0.5);
    lose(g);
    // Nobody presses anything on GAME OVER: back to the title.
    for (var t = 0.0; t < MatchController.idleReturnTime + 2 && g.flow.screen != Screen.title; t += dt) {
      g.update(dt);
    }
    expect((g.flow.screen, g.match.warmUpDone), (Screen.title, false));
    toMenu(g);
    choose1Player(g);
    expectFight1(g, warmUp: true);
    // Nobody presses anything in the fight: "Still there?", then the title.
    skip(g);
    for (var t = 0.0; t < 200 && g.flow.screen != Screen.title; t += dt) {
      g.update(dt);
    }
    expect((g.flow.screen, g.match.warmUpDone), (Screen.title, false));
    toMenu(g);
    choose1Player(g);
    expectFight1(g, warmUp: true);
  });

  testWithGame<FighterGame>('the staff panel\'s WARM-UP off: never a warm-up, from the menu or started again', newGame, (g) async {
    await g.ready();
    g.staffWarmUp(); // (off)
    expect((g.flow.staff.warmUp, g.match.warmUpOn), (false, false));
    addTearDown(g.flow.staff.reset); // (back to its default for the other tests' store)
    toMenu(g);
    choose1Player(g);
    expectFight1(g, warmUp: false);
    lose(g);
    startAgain(g);
    expectFight1(g, warmUp: false);
    pauseStartAgain(g);
    expectFight1(g, warmUp: false);
  });
}
