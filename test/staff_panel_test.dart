import 'dart:math';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arenas.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/gamepad.dart';
import 'package:reflex_fighters/game/leaderboard.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/menu_art.dart';
import 'package:reflex_fighters/game/menu_pointer.dart' show InputKind;
import 'package:reflex_fighters/game/screens.dart';
import 'package:reflex_fighters/game/settings.dart';
import 'package:reflex_fighters/game/sounds.dart';
import 'package:reflex_fighters/game/staff_settings.dart';

// The STAFF panel on the main menu (mouse only): which menu lines show, SIMPLE FIGHTS, BACK TO TITLE AFTER, PARTY 2-4:
// FIRST TO WIN, the high scores window, CLEAR HIGH SCORES and BACK TO NORMAL SETTINGS, kept on this computer.

const dt = 1 / 60;

FighterGame newGame([ScoreStore? store]) => FighterGame(sounds: Sounds(player: (_, _) async {}, loader: (_) async {}), store: store ?? MemoryScoreStore());

void run(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    g.update(dt);
  }
}

void draw(FighterGame g) {
  final r = PictureRecorder();
  g.render(Canvas(r));
  r.endRecording().dispose();
}

/// Where the 1280 x 720 view's [view] point lands in the window (black bars around it).
Offset toWindow(Offset view, double w, double h) {
  final s = w / 1280 < h / 720 ? w / 1280 : h / 720;
  return Offset((w - 1280 * s) / 2 + view.dx * s, (h - 720 * s) / 2 + view.dy * s);
}

/// A real click (or tap) at [view].
void click(FighterGame g, Offset view, {bool touch = false}) {
  final at = toWindow(view, g.canvasSize.x, g.canvasSize.y), kind = touch ? PointerDeviceKind.touch : PointerDeviceKind.mouse;
  g.pointerEvent(PointerDownEvent(pointer: 1, position: at, kind: kind));
  g.pointerEvent(PointerUpEvent(pointer: 1, position: at, kind: kind));
}

/// From the title to the main menu with a click, its guard over.
void toMenu(FighterGame g, {bool touch = false}) {
  g.update(dt);
  click(g, const Offset(640, 360), touch: touch);
  expect(g.flow.screen, Screen.mainMenu);
  run(g, ScreenFlow.keyGuardTime + dt);
}

/// From the main menu to the panel with a click on STAFF, its guard over.
void toStaff(FighterGame g) {
  draw(g);
  click(g, MenuLayout.staffButton.center);
  expect(g.flow.screen, Screen.staff);
  run(g, ScreenFlow.keyGuardTime + dt);
  draw(g);
}

/// The panel back to the main menu with Esc, its guard over.
void leaveStaff(FighterGame g) {
  g.flow.handleKey(FlowKey.back);
  expect(g.flow.screen, Screen.mainMenu);
  run(g, ScreenFlow.keyGuardTime + dt);
}

/// Click the panel's tick box for [item].
void tick(FighterGame g, MenuItem item) => click(g, MenuLayout.staffRow(StaffSettings.canHide.indexOf(item)).center);

/// The panel's buttons on the right, top to bottom.
enum Action { simple, warmUp, idle, party, board, clear, reset }

void press(FighterGame g, Action a) => click(g, MenuLayout.staffAction(a.index).center);

/// CLEAR HIGH SCORES' YES and NO (at the right end of its row).
/// The CLEAR HIGH SCORES row, and its YES and NO while it asks (at its right end).
Rect clearRow() => MenuLayout.staffAction(Action.clear.index);
Offset yes() => MenuLayout.staffYesIn(clearRow()).center;
Offset no() => MenuLayout.staffNoIn(clearRow()).center;

/// A whole click (press and let go) at [view], [held] seconds between them.
void slowClick(FighterGame g, Offset view, double held) {
  pointer(g, view, down: true);
  run(g, held);
  pointer(g, view, down: false);
}

/// A mouse button (or a finger) going down or up at [view], on its own.
void pointer(FighterGame g, Offset view, {required bool down, bool touch = false}) {
  final at = toWindow(view, g.canvasSize.x, g.canvasSize.y), kind = touch ? PointerDeviceKind.touch : PointerDeviceKind.mouse;
  g.pointerEvent(down ? PointerDownEvent(pointer: 1, position: at, kind: kind) : PointerUpEvent(pointer: 1, position: at, kind: kind));
}

/// The mouse moving (no button down) to [view].
void hover(FighterGame g, Offset view) =>
    g.pointerEvent(PointerHoverEvent(position: toWindow(view, g.canvasSize.x, g.canvasSize.y), kind: PointerDeviceKind.mouse));

/// A store that saves until [blocked], then forgets every write (as a full or blocked browser store does), or throws
/// when [throws].
class FlakyStore implements ScoreStore {
  final values = <String, String>{};
  bool blocked = false, throws = false;

  @override
  String? read(String key) {
    if (throws) throw StateError('no storage');
    return values[key];
  }

  @override
  void write(String key, String value) {
    if (throws) throw StateError('no storage');
    if (!blocked) values[key] = value;
  }
}

/// A made-up controller (index 0): its buttons pressed and let go.
final padButtons = List<bool>.filled(18, false);

FighterGame newPadGame() {
  padButtons.fillRange(0, 18, false);
  return FighterGame(
      sounds: Sounds(player: (_, _) async {}, loader: (_) async {}),
      store: MemoryScoreStore(),
      gamepads: Gamepads(reader: () => [PadSnapshot(index: 0, buttons: [...padButtons], axes: const [0, 0, 0, 0])]));
}

/// Press and let go of controller button [b] (12: up, 13: down on the cross).
void padTap(FighterGame g, int b) {
  padButtons[b] = true;
  g.update(dt);
  padButtons[b] = false;
  g.update(dt);
}

List<Object> hitIds(FighterGame g) {
  draw(g);
  return [for (final h in g.menuHits) h.id];
}

/// Run until the round is fighting (or the match is over), at most 30 s.
void untilFighting(FighterGame g) {
  for (var t = 0.0; t < 30 && g.match.phase != MatchPhase.fighting && g.match.phase != MatchPhase.matchOver; t += dt) {
    g.update(dt);
  }
}

/// In the round going on now: an easy arena, no stations, and no item can drop (nor lies on the floor).
void expectSimple(FighterGame g, String when) {
  expect(Arenas.isEasy(g.match.arena!), isTrue, reason: '$when: ${g.match.arena!.id} is easy');
  expect(g.match.stations.all, isEmpty, reason: '$when: no stations');
  expect([for (final i in g.match.items) i.dropWeight], everyElement(0), reason: '$when: no item drops');
  expect(g.match.itemsOnFloor, isEmpty, reason: '$when: no item on the floor');
}

void main() {
  testWithGame<FighterGame>('hidden lines leave the menu with no gaps; Up, Down and clicks follow the lines that show; never on a hidden one', newGame,
      (g) async {
    await g.ready();
    toMenu(g);
    g.flow.handleKey(FlowKey.up); // 1 PLAYER -> SETTINGS (the last line)
    expect(g.flow.menuChoice, MenuItem.settings);
    toStaff(g);
    tick(g, MenuItem.twoPlayer);
    tick(g, MenuItem.settings);
    expect(g.flow.staff.menuItems, [MenuItem.survival, MenuItem.party, MenuItem.howToPlay, MenuItem.leaderboard]);
    expect(g.flow.menuChoice, MenuItem.survival, reason: 'the highlight left the hidden SETTINGS');
    leaveStaff(g);
    expect(hitIds(g), [MenuItem.survival, MenuItem.party, MenuItem.howToPlay, MenuItem.leaderboard, 'staff']);
    expect(g.menuHits[1].rect, MenuLayout.touch(MenuLayout.menuStrip(1)), reason: 'PARTY moved up into the second strip');
    final seen = <MenuItem>[];
    for (var i = 0; i < 4; i++) {
      g.flow.handleKey(FlowKey.down);
      seen.add(g.flow.menuChoice);
    }
    expect(seen, [MenuItem.party, MenuItem.howToPlay, MenuItem.leaderboard, MenuItem.survival]);
    g.flow.handleKey(FlowKey.up);
    expect(g.flow.menuChoice, MenuItem.leaderboard);
    click(g, MenuLayout.menuStrip(1).center);
    expect(g.flow.screen, Screen.join, reason: 'the second strip is PARTY now');

    // Hiding the highlighted line moves the highlight to the first line showing.
    g.flow.labShow(Screen.mainMenu);
    run(g, 0.5);
    toStaff(g);
    expect(g.flow.menuChoice, MenuItem.party); // (the last one chosen)
    tick(g, MenuItem.party);
    expect(g.flow.menuChoice, MenuItem.survival);
    tick(g, MenuItem.twoPlayer); // (back on)
    tick(g, MenuItem.survival);
    expect(g.flow.menuChoice, MenuItem.twoPlayer);
  });

  testWithGame<FighterGame>('the last game mode showing can\'t be hidden: it stays, and the help line says why', newGame, (g) async {
    await g.ready();
    toMenu(g);
    toStaff(g);
    tick(g, MenuItem.survival);
    tick(g, MenuItem.twoPlayer);
    expect(g.flow.staff.isShown(MenuItem.party), isTrue);
    tick(g, MenuItem.party);
    expect(g.flow.staff.isShown(MenuItem.party), isTrue);
    expect((g.staffNote, g.staffNoteLeft > 0), (FighterGame.lastModeNote, true));
    tick(g, MenuItem.settings); // (SETTINGS is no game mode: it can go)
    expect(g.flow.staff.menuItems, [MenuItem.party, MenuItem.howToPlay, MenuItem.leaderboard]);
  });

  group('kept on this computer', () {
    final store = MemoryScoreStore(); // (one computer: the second test is the page opened again after the first)

    testWithGame<FighterGame>('every choice is saved as it is made', () => newGame(store), (g) async {
      await g.ready();
      toMenu(g);
      toStaff(g);
      tick(g, MenuItem.party);
      tick(g, MenuItem.settings);
      press(g, Action.simple);
      press(g, Action.warmUp); // on -> off
      press(g, Action.idle); // 60 -> 20
      press(g, Action.idle); // -> 30
      press(g, Action.party); // 3 -> 2
      final again = StaffSettings(store);
      expect(again.menuItems, [MenuItem.survival, MenuItem.twoPlayer, MenuItem.howToPlay, MenuItem.leaderboard]);
      expect((again.simpleFights, again.warmUp, again.idleSeconds, again.partyWins), (true, false, 30, 2));
    });

    testWithGame<FighterGame>('...the page opened again has them all, the match too; BACK TO NORMAL SETTINGS puts every one back (and saves it)',
        () => newGame(store), (g) async {
      await g.ready();
      final s = g.flow.staff;
      expect(s.menuItems, [MenuItem.survival, MenuItem.twoPlayer, MenuItem.howToPlay, MenuItem.leaderboard]);
      expect((s.simpleFights, s.warmUp, s.idleSeconds, s.partyWins), (true, false, 30, 2));
      expect((g.match.simpleFights, g.match.warmUpOn, g.match.partyWins), (true, false, 2));
      expect(g.match.arenas.every(Arenas.isEasy), isTrue);

      toMenu(g);
      toStaff(g);
      press(g, Action.reset);
      expect(s.menuItems, MenuItem.values);
      expect((s.simpleFights, s.warmUp, s.idleSeconds, s.partyWins), (false, true, 60, 3));
      expect((g.match.simpleFights, g.match.warmUpOn, g.match.partyWins), (false, true, 3));
      expect(g.match.arenas.length, Arenas.playable.length);
      expect(g.staffNote, FighterGame.resetNote);
      final reread = StaffSettings(store);
      expect(reread.menuItems, MenuItem.values);
      expect((reread.simpleFights, reread.warmUp, reread.idleSeconds, reread.partyWins), (false, true, 60, 3));
    });
  });

  test('broken saved values give the defaults, and never a menu with no game mode', () {
    final broken = MemoryScoreStore()
      ..write(StaffSettings.hiddenKey, 'survival,twoPlayer,party,nonsense')
      ..write(StaffSettings.simpleKey, 'maybe')
      ..write(StaffSettings.idleKey, '7')
      ..write(StaffSettings.partyKey, 'lots');
    final b = StaffSettings(broken);
    expect(b.menuItems, MenuItem.values);
    expect((b.simpleFights, b.idleSeconds, b.partyWins), (false, 60, 3));
    expect(StaffSettings(MemoryScoreStore()..write(StaffSettings.hiddenKey, 'settings,party')).menuItems,
        [MenuItem.survival, MenuItem.twoPlayer, MenuItem.howToPlay, MenuItem.leaderboard]);
  });

  testWithGame<FighterGame>('SIMPLE FIGHTS: easy arenas, no stations, no items for whole matches (2 PLAYERS and 1 PLAYER); off again, all back',
      newGame, (g) async {
    await g.ready();
    toMenu(g);
    toStaff(g);
    press(g, Action.simple);
    expect((g.flow.staff.simpleFights, g.staffNote), (true, FighterGame.simpleNote));
    expect(g.match.arenas.every(Arenas.isEasy), isTrue);
    leaveStaff(g);

    for (final item in [MenuItem.twoPlayer, MenuItem.survival]) {
      g.chooseFromMenu(item);
      expect(g.flow.screen, Screen.playing);
      var played = 0;
      for (var round = 1; round <= 6 && g.match.phase != MatchPhase.matchOver; round++) {
        untilFighting(g);
        if (g.match.phase == MatchPhase.matchOver) break;
        run(g, 20); // (long enough for items to drop in a normal fight)
        expectSimple(g, '$item round $round');
        played++;
        g.match.labEndRound(item == MenuItem.twoPlayer ? 1 + round % 2 : 1);
      }
      expect(played, greaterThanOrEqualTo(2), reason: '$item: a whole match');
      g.flow.labShow(Screen.mainMenu);
      run(g, 0.5);
    }

    // Off again, and the next match is in the very same arena as the last: its stations and items are back.
    final withStations = Arenas.playable.firstWhere((a) => a.layout.stations.isNotEmpty);
    g.match.arenas = [withStations];
    g.chooseFromMenu(MenuItem.twoPlayer);
    untilFighting(g);
    expect(g.match.arena, withStations);
    expect(g.match.stations.all, isEmpty);
    g.flow.labShow(Screen.mainMenu);
    run(g, 0.5);
    toStaff(g);
    press(g, Action.simple);
    expect(g.match.simpleFights, isFalse);
    leaveStaff(g);
    g.match.arenas = [withStations];
    g.chooseFromMenu(MenuItem.twoPlayer);
    untilFighting(g);
    expect(g.match.arena, withStations);
    expect(g.match.stations.all, hasLength(withStations.layout.stations.length));
    expect([for (final i in g.match.items) i.dropWeight], contains(greaterThan(0)));
  });

  test('there are enough easy arenas to play in a row', () {
    expect(Arenas.easy.length, greaterThanOrEqualTo(8));
    expect(Arenas.easy.every(Arenas.isEasy), isTrue);
    final shuffled = Arenas.shuffled(Random(1), from: Arenas.easy);
    expect(shuffled.toSet(), Arenas.easy.toSet());
  });

  testWithGame<FighterGame>('BACK TO TITLE AFTER 20 s: the main menu goes back after 20 s; HOW TO PLAY and the panel still after 60', newGame,
      (g) async {
    await g.ready();
    toMenu(g);
    toStaff(g);
    press(g, Action.idle);
    expect(g.flow.staff.idleSeconds, 20);
    leaveStaff(g);
    run(g, 19);
    expect(g.flow.screen, Screen.mainMenu);
    run(g, 1.5);
    expect(g.flow.screen, Screen.title);

    for (final screen in [Screen.howToPlay, Screen.staff]) {
      g.flow.labShow(screen);
      run(g, 59);
      expect(g.flow.screen, screen, reason: '$screen keeps 60 s');
      run(g, 1.5);
      expect(g.flow.screen, Screen.title, reason: '$screen after 60 s');
    }
  });

  testWithGame<FighterGame>('PARTY 2-4: FIRST TO WIN 2 ROUNDS makes PARTY first to 2 wins; the other modes are as before', newGame, (g) async {
    await g.ready();
    expect(g.match.winsNeeded, MatchController.roundsToWin);
    toMenu(g);
    toStaff(g);
    press(g, Action.party);
    expect(g.flow.staff.partyWins, 2);
    g.match.mode = GameMode.party;
    expect(g.match.winsNeeded, 2);
    for (final mode in [GameMode.twoPlayer, GameMode.survival]) {
      g.match.mode = mode;
      expect(g.match.winsNeeded, MatchController.roundsToWin, reason: '$mode');
    }
    press(g, Action.party); // (round and round: back to 3)
    g.match.mode = GameMode.party;
    expect(g.match.winsNeeded, 3);
  });

  testWithGame<FighterGame>('CLEAR HIGH SCORES asks first: a YES in the first 0.5 s and NO clear nothing; a later YES empties the board', newGame,
      (g) async {
    await g.ready();
    g.flow.leaderboard.add(LeaderboardEntry(initials: 'ABC', beaten: 7, when: DateTime(2026)));
    g.match.run.best = 7;
    toMenu(g);
    toStaff(g);
    press(g, Action.clear);
    expect(g.askingToClear, isTrue);
    expect(hitIds(g), containsAll(['staff-yes', 'staff-no']));
    click(g, yes()); // (the second click of a double click)
    expect((g.askingToClear, g.flow.leaderboard.entries.length), (true, 1));
    click(g, no());
    expect((g.askingToClear, g.flow.leaderboard.entries.length), (false, 1));

    press(g, Action.clear);
    run(g, FighterGame.askGuardTime + 0.1);
    draw(g);
    click(g, yes());
    expect((g.askingToClear, g.flow.leaderboard.entries.length, g.match.run.best), (false, 0, 0));
    expect(g.flow.leaderboard.store.read(Leaderboard.storageKey), '[]');
    expect(g.staffNote, FighterGame.clearedNote);

    // Leaving the panel forgets the question.
    press(g, Action.clear);
    leaveStaff(g);
    expect(g.askingToClear, isFalse);
  });

  testWithGame<FighterGame>('OPEN HIGH SCORES WINDOW opens the window; a blocked one says so on the help line', newGame, (g) async {
    await g.ready();
    var opened = 0, allowed = true;
    g.openBoardWindow = () {
      opened++;
      return allowed;
    };
    toMenu(g);
    toStaff(g);
    press(g, Action.board);
    expect((opened, g.staffNoteLeft), (1, 0));
    allowed = false;
    press(g, Action.board);
    expect((opened, g.staffNote, g.staffNoteLeft > 0), (2, FighterGame.boardBlockedNote, true));
  });

  testWithGame<FighterGame>('mouse only: after a touch no STAFF button and the panel offers only BACK; no key opens or changes anything there',
      newGame, (g) async {
    await g.ready();
    // The keys on the main menu never reach the STAFF button.
    g.flow.handleKey(FlowKey.choose);
    run(g, ScreenFlow.keyGuardTime + dt);
    for (var i = 0; i < MenuItem.values.length; i++) {
      g.flow.handleKey(FlowKey.down);
      expect(g.flow.screen, Screen.mainMenu);
    }
    expect(g.flow.menuChoice, MenuItem.survival, reason: 'round and round the lines, no STAFF stop');

    // On the panel, every key but Esc does nothing.
    toStaff(g);
    for (final key in FlowKey.values.where((k) => k != FlowKey.back)) {
      g.flow.handleKey(key);
    }
    final s = g.flow.staff;
    expect(s.menuItems, MenuItem.values);
    expect((g.flow.screen, s.simpleFights, s.idleSeconds, s.partyWins), (Screen.staff, false, 60, 3));
    leaveStaff(g);

    // After a touch: no STAFF button, and a panel reached anyway offers only BACK.
    click(g, MenuLayout.menuStrip(5).center, touch: true); // (a tap: SETTINGS)
    expect(g.lastInput, InputKind.touch);
    g.flow.labShow(Screen.mainMenu);
    run(g, 0.5);
    expect(hitIds(g), isNot(contains('staff')));
    click(g, MenuLayout.staffButton.center, touch: true);
    expect(g.flow.screen, Screen.mainMenu);
    g.flow.labShow(Screen.staff);
    run(g, 0.5);
    expect(hitIds(g), ['back']);
  });

  group('HOW TO PLAY and HIGH SCORES can be hidden too', () {
    test('both show by default, also when an older saved choice doesn\'t name them', () {
      expect(StaffSettings.canHide, MenuItem.values, reason: 'every menu line has a tick box, in the menu\'s order');
      expect(StaffSettings().menuItems, MenuItem.values);
      final older = StaffSettings(MemoryScoreStore()..write(StaffSettings.hiddenKey, 'settings,party'));
      expect(older.menuItems, [MenuItem.survival, MenuItem.twoPlayer, MenuItem.howToPlay, MenuItem.leaderboard]);
    });

    testWithGame<FighterGame>('hidden: keys, mouse and touch skip them and the menu closes the gap; BACK TO NORMAL SETTINGS shows them again', newGame,
        (g) async {
      await g.ready();
      toMenu(g);
      toStaff(g);
      tick(g, MenuItem.howToPlay);
      tick(g, MenuItem.leaderboard);
      expect(g.flow.staff.menuItems, [MenuItem.survival, MenuItem.twoPlayer, MenuItem.party, MenuItem.settings]);
      leaveStaff(g);
      expect(hitIds(g), [MenuItem.survival, MenuItem.twoPlayer, MenuItem.party, MenuItem.settings, 'staff']);
      expect(g.menuHits[3].rect, MenuLayout.touch(MenuLayout.menuStrip(3)), reason: 'SETTINGS moved up to the fourth strip');
      final seen = <MenuItem>[];
      for (var i = 0; i < 4; i++) {
        g.flow.handleKey(FlowKey.down);
        seen.add(g.flow.menuChoice);
      }
      expect(seen, [MenuItem.twoPlayer, MenuItem.party, MenuItem.settings, MenuItem.survival]);
      g.flow.handleKey(FlowKey.up);
      expect(g.flow.menuChoice, MenuItem.settings);

      click(g, MenuLayout.menuStrip(3).center); // the mouse: the fourth strip is SETTINGS now
      expect(g.flow.screen, Screen.settings);
      g.flow.labShow(Screen.mainMenu);
      run(g, 0.5);
      click(g, MenuLayout.menuStrip(3).center, touch: true); // a finger too
      expect(g.flow.screen, Screen.settings);
      g.flow.labShow(Screen.mainMenu);
      run(g, 0.5);
      click(g, MenuLayout.menuStrip(4).center, touch: true); // (under the strips now: nothing)
      expect(g.flow.screen, Screen.mainMenu);

      // BACK TO NORMAL SETTINGS (with the mouse again).
      hover(g, const Offset(300, 300));
      hover(g, const Offset(310, 300));
      toStaff(g);
      press(g, Action.reset);
      expect(g.flow.staff.menuItems, MenuItem.values);
    });

    testWithGame<FighterGame>('hidden: a controller skips them too', newPadGame, (g) async {
      await g.ready();
      toMenu(g);
      toStaff(g);
      tick(g, MenuItem.howToPlay);
      tick(g, MenuItem.leaderboard);
      leaveStaff(g);
      g.update(dt); // (the controller seen)
      final seen = <MenuItem>[];
      for (var i = 0; i < 4; i++) {
        padTap(g, 13);
        run(g, 0.3);
        seen.add(g.flow.menuChoice);
      }
      expect(seen, [MenuItem.twoPlayer, MenuItem.party, MenuItem.settings, MenuItem.survival]);
      padTap(g, 12);
      expect(g.flow.menuChoice, MenuItem.settings);
    });

    testWithGame<FighterGame>('one game mode still always stays, with every other line hidden', newGame, (g) async {
      await g.ready();
      toMenu(g);
      toStaff(g);
      for (final item in StaffSettings.canHide) {
        tick(g, item);
      }
      expect(g.flow.staff.menuItems, [MenuItem.party]);
      expect(g.staffNote, FighterGame.lastModeNote);
      leaveStaff(g);
      expect(hitIds(g), [MenuItem.party, 'staff']);
      g.flow.handleKey(FlowKey.down);
      expect(g.flow.menuChoice, MenuItem.party);
    });

    testWithGame<FighterGame>('HIGH SCORES hidden only hides the line: a good run still asks for initials and is saved; the window still opens',
        newGame, (g) async {
      await g.ready();
      var opened = 0;
      g.openBoardWindow = () {
        opened++;
        return true;
      };
      toMenu(g);
      toStaff(g);
      tick(g, MenuItem.leaderboard);
      tick(g, MenuItem.howToPlay);
      press(g, Action.board);
      expect(opened, 1);
      leaveStaff(g);
      g.flow.labInitials(5);
      expect(g.flow.screen, Screen.initials);
      run(g, 1); // (its guard)
      g.flow.pointInitialsOk();
      expect(g.flow.leaderboard.entries.map((e) => e.beaten), [5]);
      expect(g.flow.leaderboard.store.read(Leaderboard.storageKey), contains('"beaten":5'));
    });

    testWithGame<FighterGame>('the panel fits in 1280 x 720 with no two buttons on top of each other (with the question showing too)', newGame,
        (g) async {
      await g.ready();
      toMenu(g);
      toStaff(g);
      for (final asking in [false, true]) {
        if (asking) press(g, Action.clear);
        draw(g);
        final hits = g.menuHits;
        expect(hits, hasLength(1 + 6 + 7 + (asking ? 1 : 0)), reason: 'asking: YES and NO instead of the row');
        for (final (i, a) in hits.indexed) {
          expect(const Rect.fromLTWH(0, 0, 1280, 720).intersect(a.rect), a.rect, reason: '${a.id} inside the view');
          for (final b in hits.skip(i + 1)) {
            expect(a.rect.overlaps(b.rect), isFalse, reason: '${a.id} and ${b.id}');
          }
        }
      }
      for (var i = 0; i < 6; i++) {
        expect(MenuLayout.staffRow(i).top, greaterThan(MenuLayout.staffHeadY + 12), reason: 'under the headings');
      }
      expect(MenuLayout.staffHelp.dy + 14, lessThanOrEqualTo(720));
      expect(MenuLayout.staffHelp.dy - 14, greaterThan(MenuLayout.staffAction(Action.values.length - 1).bottom), reason: 'the help line under the rows');
    });
  });

  group('Junie\'s review', () {
    testWithGame<FighterGame>('2: a press on YES begun inside the guard never clears, even let go after it', newGame, (g) async {
      await g.ready();
      g.flow.leaderboard.add(LeaderboardEntry(initials: 'ABC', beaten: 7, when: DateTime(2026)));
      toMenu(g);
      toStaff(g);
      press(g, Action.clear);
      draw(g);
      run(g, 0.2);
      pointer(g, yes(), down: true); // pressed 0.2 s after the question...
      run(g, FighterGame.askGuardTime);
      pointer(g, yes(), down: false); // ...let go 0.7 s after it
      expect(g.flow.leaderboard.entries, hasLength(1));
      expect(g.askingToClear, isTrue);
      pointer(g, yes(), down: true); // a fresh press after the guard: yes
      pointer(g, yes(), down: false);
      expect(g.flow.leaderboard.entries, isEmpty);
    });

    testWithGame<FighterGame>('3: when the browser can\'t save, the panel says so and the scores don\'t show as cleared; nothing crashes',
        () => newGame(FlakyStore()), (g) async {
      await g.ready();
      final store = g.flow.leaderboard.store as FlakyStore;
      g.flow.leaderboard.add(LeaderboardEntry(initials: 'ABC', beaten: 7, when: DateTime(2026)));
      g.match.run.best = 7;
      toMenu(g);
      toStaff(g);
      press(g, Action.idle);
      expect(g.flow.staff.saveFailed, isFalse);
      expect(g.staffNoteLeft, 0);

      store.blocked = true;
      for (final (what, act) in [
        ('a tick box', () => tick(g, MenuItem.settings)),
        ('SIMPLE FIGHTS', () => press(g, Action.simple)),
        ('BACK TO TITLE AFTER', () => press(g, Action.idle)),
        ('PARTY 2-4: FIRST TO WIN', () => press(g, Action.party)),
        ('BACK TO NORMAL SETTINGS', () => press(g, Action.reset)),
      ]) {
        g.staffNoteLeft = 0;
        act();
        expect((g.flow.staff.saveFailed, g.staffNote, g.staffNoteLeft > 0), (true, FighterGame.saveFailedNote, true), reason: what);
      }

      press(g, Action.clear);
      run(g, FighterGame.askGuardTime + 0.1);
      draw(g);
      click(g, yes());
      expect(g.staffNote, FighterGame.clearFailedNote);
      expect((g.flow.leaderboard.entries.length, g.match.run.best), (1, 7), reason: 'still saved, so still shown');

      store.blocked = false;
      press(g, Action.idle);
      expect(g.flow.staff.saveFailed, isFalse, reason: 'saving again works');

      store.throws = true; // a store that throws: still no crash
      press(g, Action.party);
      expect(g.staffNote, FighterGame.saveFailedNote);
      expect(g.flow.leaderboard.clear(), isFalse);
      expect(StaffSettings(store).menuItems, MenuItem.values);
    });

    testWithGame<FighterGame>('4: a touch hides STAFF and a key or controller press never shows it; a real mouse move or click does', newPadGame,
        (g) async {
      await g.ready();
      toMenu(g);
      expect(hitIds(g), contains('staff'));
      click(g, const Offset(900, 100), touch: true); // a tap on nothing
      expect(hitIds(g), isNot(contains('staff')));
      g.onKeyEvent(const KeyDownEvent(physicalKey: PhysicalKeyboardKey.keyX, logicalKey: LogicalKeyboardKey.keyX, timeStamp: Duration.zero),
          {LogicalKeyboardKey.keyX});
      g.onKeyEvent(const KeyUpEvent(physicalKey: PhysicalKeyboardKey.keyX, logicalKey: LogicalKeyboardKey.keyX, timeStamp: Duration.zero), {});
      expect(g.lastInput, InputKind.keys);
      expect(hitIds(g), isNot(contains('staff')), reason: 'a key press');
      padTap(g, 13);
      expect(g.lastInput, InputKind.pad);
      expect(hitIds(g), isNot(contains('staff')), reason: 'a controller press');
      hover(g, const Offset(900, 100));
      hover(g, const Offset(900, 100));
      expect(hitIds(g), contains('staff'), reason: 'a real mouse move');

      click(g, const Offset(900, 100), touch: true);
      expect(hitIds(g), isNot(contains('staff')));
      click(g, const Offset(900, 100)); // a mouse click
      expect(hitIds(g), contains('staff'));
      padTap(g, 13);
      g.flow.handleKey(FlowKey.down);
      expect(hitIds(g), contains('staff'), reason: 'keys and controllers don\'t hide it either');
    });

    testWithGame<FighterGame>('5: after an arena is unpinned, the next round follows SIMPLE FIGHTS, even in the same arena; pinned, as before',
        newGame, (g) async {
      await g.ready();
      final m = g.match, withStations = Arenas.playable.firstWhere((a) => a.layout.stations.isNotEmpty);
      m.simpleFights = true;
      g.flow.labShow(Screen.mainMenu);
      run(g, 0.5);
      expect(m.setArena(withStations), isTrue); // (the Test Lab or the builder)
      m.labStartMatch(GameMode.twoPlayer);
      untilFighting(g);
      expect(m.arena, withStations);
      expect(m.stations.all, hasLength(withStations.layout.stations.length), reason: 'pinned: as before');
      expect([for (final i in m.items) i.dropWeight], contains(greaterThan(0)));

      m.unpinArena();
      m.arenas = [withStations];
      m.labEndRound(1);
      untilFighting(g);
      expect(m.arena, withStations);
      expect(m.stations.all, isEmpty);
      expect([for (final i in m.items) i.dropWeight], everyElement(0));
    });

  });

  group('YES and NO in the CLEAR HIGH SCORES row', () {
    /// A game on the panel with one score on the board.
    Future<void> ready(FighterGame g) async {
      await g.ready();
      g.flow.leaderboard.add(LeaderboardEntry(initials: 'ABC', beaten: 7, when: DateTime(2026)));
      toMenu(g);
      toStaff(g);
    }

    String clearLabel(FighterGame g) => g.menuScreens.staffActions.firstWhere((a) => a.$1 == 'staff-clear').$2;

    testWithGame<FighterGame>('asking: the same row says ARE YOU SURE? with YES and NO at its right end; nothing below, no row moves', newGame,
        (g) async {
      await ready(g);
      draw(g);
      final before = {for (final h in g.menuHits) h.id: h.rect};
      press(g, Action.clear);
      expect(clearLabel(g), 'ARE YOU SURE?');
      draw(g);
      final hits = {for (final h in g.menuHits) h.id: h.rect};
      for (final id in ['staff-yes', 'staff-no']) {
        expect(clearRow().contains(hits[id]!.topLeft) && clearRow().contains(hits[id]!.bottomRight), isTrue, reason: '$id inside the row');
        expect(hits[id]!.center.dx, greaterThan(clearRow().center.dx), reason: '$id on the right');
      }
      for (final MapEntry(:key, :value) in before.entries) {
        if (key != 'staff-clear') expect(hits[key], value, reason: '$key stays where it was');
      }
      expect(hits.values.where((r) => r.top >= MenuLayout.staffAction(Action.values.length - 1).bottom && r != MenuLayout.touch(MenuLayout.back, right: 10)), isEmpty,
          reason: 'nothing new under the rows');
    });

    testWithGame<FighterGame>('asking: only YES and NO can be clicked in the row; a click on the question does nothing', newGame, (g) async {
      await ready(g);
      press(g, Action.clear);
      draw(g);
      expect(hitIds(g), isNot(contains('staff-clear')));
      run(g, 1);
      for (final at in [Offset(clearRow().left + 60, clearRow().center.dy), clearRow().center, Offset(clearRow().right - 4, clearRow().center.dy)]) {
        click(g, at);
        expect(g.askingToClear, isTrue, reason: 'a click at $at');
        expect(g.flow.leaderboard.entries, hasLength(1));
      }
    });

    for (final (name, clicks) in [
      ('a double click on the row', [(Action.clear, 0.0), (null, 0.12)]),
      ('a double click: the second on YES', [(Action.clear, 0.0), (true, 0.12)]),
      ('a fast triple click on YES', [(Action.clear, 0.0), (true, 0.12), (true, 0.12)]),
      ('a triple click whose last press is just inside the guard and let go after it', [(Action.clear, 0.0), (true, 0.15), (true, 0.25)]),
    ]) {
      testWithGame<FighterGame>('never clears: $name', newGame, (g) async {
        await ready(g);
        for (final (what, wait) in clicks) {
          run(g, wait);
          draw(g);
          final at = what == Action.clear ? MenuLayout.staffAction(Action.clear.index).center : (what == true ? yes() : clearRow().center);
          slowClick(g, at, what == true && wait == 0.25 ? 0.3 : 0.05);
        }
        expect(g.flow.leaderboard.entries, hasLength(1));
        // ...and YES after the guard still works.
        run(g, FighterGame.askGuardTime);
        draw(g);
        click(g, yes());
        expect(g.flow.leaderboard.entries, isEmpty);
      });
    }

    testWithGame<FighterGame>('NO, or leaving the panel, brings back CLEAR HIGH SCORES and clears nothing', newGame, (g) async {
      await ready(g);
      press(g, Action.clear);
      draw(g);
      run(g, 1);
      click(g, no());
      expect((g.askingToClear, clearLabel(g), g.flow.leaderboard.entries.length), (false, 'CLEAR HIGH SCORES', 1));
      expect(hitIds(g), containsAll(['staff-clear']));
      expect(hitIds(g), isNot(contains('staff-yes')));
      press(g, Action.clear);
      leaveStaff(g);
      g.update(dt);
      expect((g.askingToClear, clearLabel(g), g.flow.leaderboard.entries.length), (false, 'CLEAR HIGH SCORES', 1));
    });
  });

  group('SETTINGS or HOW TO PLAY hidden: the pause box too', () {
    /// Hide [item] (SETTINGS unless said) in the STAFF panel (with the mouse), back on the main menu.
    void hideSettings(FighterGame g, [MenuItem item = MenuItem.settings]) {
      if (g.flow.screen == Screen.title) {
        toMenu(g);
      } else {
        g.flow.labShow(Screen.mainMenu);
        run(g, ScreenFlow.keyGuardTime + dt);
      }
      toStaff(g);
      tick(g, item);
      leaveStaff(g);
    }

    /// Into a match in [mode] and the pause box, its guard over.
    void pauseIn(FighterGame g, GameMode mode) {
      g.flow.labShow(Screen.mainMenu);
      g.match.labStartMatch(mode);
      g.flow.labFollowMatch();
      untilFighting(g);
      g.flow.handleKey(FlowKey.back);
      expect(g.flow.screen, Screen.paused);
      run(g, ScreenFlow.keyGuardTime + dt);
      draw(g);
    }

    const four = [PauseItem.resume, PauseItem.restart, PauseItem.howToPlay, PauseItem.mainMenu];

    testWithGame<FighterGame>('four lines closing the gap in a shorter card, in 1 PLAYER, 2 PLAYERS and PARTY; no button where the fifth was',
        newGame, (g) async {
      await g.ready();
      hideSettings(g);
      for (final mode in [GameMode.survival, GameMode.twoPlayer, GameMode.party]) {
        pauseIn(g, mode);
        expect(g.flow.pauseItems, four, reason: '$mode');
        expect(hitIds(g), four, reason: '$mode');
        for (final (i, h) in g.menuHits.indexed) {
          expect(h.rect, MenuLayout.touch(MenuLayout.pauseStrip(i, 4), right: 10), reason: '$mode ${h.id} in strip $i');
        }
        final card = MenuLayout.pauseCardFor(4), full = MenuLayout.pauseCardFor(5);
        expect(card.bottom - MenuLayout.pauseStrip(3, 4).bottom, full.bottom - MenuLayout.pauseStrip(4, 5).bottom, reason: 'the same room under the last');
        expect(card, MenuLayout.pauseCard); // (four lines: the card where it always was)
        click(g, MenuLayout.pauseStrip(4, 5).center); // where the fifth strip is with all five: nothing
        expect(g.flow.screen, Screen.paused, reason: '$mode');
      }
    });

    testWithGame<FighterGame>('keys, mouse and a finger skip it; the highlight never lands on it; SETTINGS never opens', newGame, (g) async {
      await g.ready();
      hideSettings(g);
      pauseIn(g, GameMode.twoPlayer);
      final seen = <PauseItem>[];
      for (var i = 0; i < 4; i++) {
        g.flow.handleKey(FlowKey.down);
        seen.add(g.flow.pauseChoice);
      }
      expect(seen, [PauseItem.restart, PauseItem.howToPlay, PauseItem.mainMenu, PauseItem.resume]);
      g.flow.handleKey(FlowKey.up);
      expect(g.flow.pauseChoice, PauseItem.mainMenu);
      expect(g.flow.pointAt(PauseItem.settings), isFalse);
      expect(g.flow.pauseChoice, PauseItem.mainMenu);
      g.flow.openSettings(from: Screen.paused);
      expect(g.flow.screen, Screen.paused, reason: 'no way into SETTINGS');

      hover(g, MenuLayout.pauseStrip(1, 4).center + const Offset(0, -5));
      hover(g, MenuLayout.pauseStrip(1, 4).center);
      expect(g.flow.pauseChoice, PauseItem.restart);
      click(g, MenuLayout.pauseStrip(3, 4).center); // the mouse: the fourth line is QUIT TO MENU now
      expect(g.flow.screen, Screen.mainMenu);

      pauseIn(g, GameMode.survival); // a finger, as on a phone
      click(g, MenuLayout.pauseStrip(3, 4).center, touch: true);
      expect(g.flow.screen, Screen.mainMenu);
    });

    testWithGame<FighterGame>('a controller skips it too', newPadGame, (g) async {
      await g.ready();
      hideSettings(g);
      pauseIn(g, GameMode.twoPlayer);
      final seen = <PauseItem>[];
      for (var i = 0; i < 4; i++) {
        padTap(g, 13);
        run(g, 0.3);
        seen.add(g.flow.pauseChoice);
      }
      expect(seen, [PauseItem.restart, PauseItem.howToPlay, PauseItem.mainMenu, PauseItem.resume]);
    });

    testWithGame<FighterGame>('shown: all five lines; BACK TO NORMAL SETTINGS brings the line back', newGame, (g) async {
      await g.ready();
      pauseIn(g, GameMode.twoPlayer);
      expect(hitIds(g), PauseItem.values);
      for (final (i, h) in g.menuHits.indexed) {
        expect(h.rect, MenuLayout.touch(MenuLayout.pauseStrip(i, 5), right: 10));
      }
      for (var i = 0; i < 5; i++) {
        g.flow.handleKey(FlowKey.down);
      }
      expect(g.flow.pauseChoice, PauseItem.resume, reason: 'five lines round');

      hideSettings(g);
      pauseIn(g, GameMode.twoPlayer);
      expect(hitIds(g), four);
      g.flow.labShow(Screen.mainMenu);
      run(g, 0.5);
      toStaff(g);
      press(g, Action.reset);
      leaveStaff(g);
      pauseIn(g, GameMode.twoPlayer);
      expect(hitIds(g), PauseItem.values);
      click(g, MenuLayout.pauseStrip(2, 5).center);
      expect((g.flow.screen, g.flow.settingsOverMatch), (Screen.settings, true));
    });

    testWithGame<FighterGame>('the choices made in SETTINGS stay as they are while it is hidden', newGame, (g) async {
      await g.ready();
      final before = {for (final item in SettingItem.values) item: g.flow.settings.valueOf(item)};
      g.flow.settings.setValue(SettingItem.music, 1);
      g.flow.settings.setValue(SettingItem.shake, 0);
      final set = {for (final item in SettingItem.values) item: g.flow.settings.valueOf(item)};
      expect(set, isNot(before));
      hideSettings(g);
      pauseIn(g, GameMode.survival);
      g.flow.handleKey(FlowKey.back);
      run(g, 2);
      expect({for (final item in SettingItem.values) item: g.flow.settings.valueOf(item)}, set);
      expect(g.menuCalm, isTrue, reason: 'SCREEN SHAKE OFF still calms the menus');
    });

    testWithGame<FighterGame>('HOW TO PLAY hidden: four lines in the shorter card; keys, mouse, a finger and a controller skip it; it never opens', newPadGame, (g) async {
      await g.ready();
      hideSettings(g, MenuItem.howToPlay);
      const shown = [PauseItem.resume, PauseItem.restart, PauseItem.settings, PauseItem.mainMenu];
      pauseIn(g, GameMode.twoPlayer);
      expect(hitIds(g), shown);
      for (final (i, h) in g.menuHits.indexed) {
        expect(h.rect, MenuLayout.touch(MenuLayout.pauseStrip(i, 4), right: 10));
      }
      final seen = <PauseItem>[];
      for (var i = 0; i < 4; i++) {
        g.flow.handleKey(FlowKey.down);
        seen.add(g.flow.pauseChoice);
      }
      expect(seen, [PauseItem.restart, PauseItem.settings, PauseItem.mainMenu, PauseItem.resume]);
      seen.clear();
      for (var i = 0; i < 4; i++) {
        padTap(g, 13); // (D-pad down)
        run(g, 0.3);
        seen.add(g.flow.pauseChoice);
      }
      expect(seen, [PauseItem.restart, PauseItem.settings, PauseItem.mainMenu, PauseItem.resume]);
      expect(g.flow.pointAt(PauseItem.howToPlay), isFalse);
      g.flow.openHowTo(from: Screen.paused);
      expect(g.flow.screen, Screen.paused, reason: 'no way into HOW TO PLAY');
      click(g, MenuLayout.pauseStrip(3, 4).center); // the mouse: the fourth line is QUIT TO MENU
      expect(g.flow.screen, Screen.mainMenu);
      pauseIn(g, GameMode.survival);
      click(g, MenuLayout.pauseStrip(3, 4).center, touch: true); // a finger
      expect(g.flow.screen, Screen.mainMenu);
    });

    testWithGame<FighterGame>('SETTINGS and HOW TO PLAY both hidden: three lines, the card as short as before', newGame, (g) async {
      await g.ready();
      hideSettings(g);
      hideSettings(g, MenuItem.howToPlay);
      pauseIn(g, GameMode.twoPlayer);
      expect(hitIds(g), [PauseItem.resume, PauseItem.restart, PauseItem.mainMenu]);
      for (final (i, h) in g.menuHits.indexed) {
        expect(h.rect, MenuLayout.touch(MenuLayout.pauseStrip(i, 3), right: 10));
      }
      expect(MenuLayout.pauseCardFor(3), const Rect.fromLTWH(400, 110, 480, 412)); // (as in 0.30.0 with SETTINGS hidden)
    });
  });
}
