import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/arena.dart' show StationKind;
import 'package:reflex_fighters/game/easy_fights.dart';
import 'package:reflex_fighters/game/fighter.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/gamepad.dart';
import 'package:reflex_fighters/game/key_chips.dart';
import 'package:reflex_fighters/game/match.dart';
import 'package:reflex_fighters/game/menu.dart';
import 'package:reflex_fighters/game/menu_pointer.dart' show InputKind;
import 'package:reflex_fighters/game/screens.dart';
import 'package:reflex_fighters/game/touch_controls.dart';

import 'gamepad_test.dart' show FakePad, keyDown, keyUp, newGame, plugged;
import 'support/menu_pick.dart';

// 1 PLAYER's warm-up (fight 1, see EasyFights) can be skipped by players who know the game: Enter, a controller's
// Share / View / minus, or SKIP on a phone. It ends at once, exactly as when its 30 seconds run out. A fresh press
// only; nothing anywhere else.

const dt = 1 / 60;
const enter = LogicalKeyboardKey.enter;
const phone = Size(844, 390);
const notch = EdgeInsets.only(left: 47, right: 47, bottom: 21);

void go(FighterGame g, double seconds) {
  for (var t = 0.0; t < seconds - 1e-9; t += dt) {
    g.update(dt);
  }
}

KeyRepeatEvent keyRepeat(LogicalKeyboardKey key) => KeyRepeatEvent(physicalKey: PhysicalKeyboardKey.keyA, logicalKey: key, timeStamp: Duration.zero);

/// 1 PLAYER, fight 1, [into] seconds into its warm-up.
Future<void> warmUp(FighterGame g, {double into = 1, bool touch = false}) async {
  await g.ready();
  if (touch) g.touchLayout = TouchLayout(phone, notch);
  g.match.labStartMatch(GameMode.survival);
  g.flow.labFollowMatch();
  if (touch) g.lastInput = InputKind.touch;
  go(g, MatchController.countdownTime + into);
  expect((g.match.inWarmUp, g.match.phase, g.canSkipWarmUp), (true, MatchPhase.fighting, true));
}

/// The warm-up just ended, skipped or run out: "FIGHT!", everyone at their starts, the full round's time.
void expectFight(FighterGame g) {
  final m = g.match;
  expect((m.inWarmUp, m.warmUpLeft, m.phase, m.banner, m.roundTimeLeft), (false, 0.0, MatchPhase.countdown, 'FIGHT!', MatchController.roundTime));
  expect((m.p1.position.x, m.p2.position.x), (m.p1.startX, m.p2.startX));
  expect((m.p1.state, m.p2.state, m.p1.inStation), (FighterState.idle, FighterState.idle, null));
  expect((m.itemBoost, m.stations.recharge, m.stations.repairs, m.cpu.warmUp, m.cpu.punchesOnly), (EasyFights.easyItems, 10.0, false, false, true));
  expect(g.skipHint, isNull, reason: 'gone with the warm-up');
}

/// The "Skip" line's parts: the word, then the chip.
Matcher chips(String chip) => equals([const KeyPart.text('Skip'), KeyPart(chip)]);

void touchDown(FighterGame g, int id, Offset at) => g.pointerEvent(PointerDownEvent(pointer: id, position: at, kind: PointerDeviceKind.touch));
void touchUp(FighterGame g, int id, Offset at) => g.pointerEvent(PointerUpEvent(pointer: id, position: at, kind: PointerDeviceKind.touch));

void main() {
  tearDown(plugged.clear);

  group('each kind of input skips it', () {
    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter]) {
      testWithGame<FighterGame>('the keyboard: ${key.keyLabel}', newGame, (g) async {
        await warmUp(g, into: 4);
        g.onKeyEvent(keyDown(key), {key});
        expectFight(g);
        g.onKeyEvent(keyUp(key), {});
        go(g, MatchController.countdownTime / 2 + dt);
        expect(g.match.phase, MatchPhase.fighting);
        go(g, 1);
        expect(g.match.roundTimeLeft, lessThan(MatchController.roundTime - 0.9), reason: 'the 60 s run');
      });
    }

    testWithGame<FighterGame>('a controller: Share (View, minus); the touchpad click still does nothing', newGame, (g) async {
      await warmUp(g);
      final pad = FakePad(0);
      plugged.add(pad);
      go(g, dt);
      pad.press(PadButton.touchpad);
      go(g, dt);
      expect(g.match.inWarmUp, isTrue);
      pad
        ..release(PadButton.touchpad)
        ..press(PadButton.share);
      go(g, dt);
      expectFight(g);
    });

    testWithGame<FighterGame>('a phone: a tap on SKIP (only while it shows)', newGame, (g) async {
      await warmUp(g, touch: true);
      expect((g.touchControlsShown, g.touch.skipShown), (true, true));
      final skip = g.touchLayout!.skip;
      touchDown(g, 1, skip);
      go(g, dt);
      expectFight(g);
      go(g, dt);
      expect(g.touch.skipShown, isFalse, reason: 'gone with the warm-up');
      touchUp(g, 1, skip);
      expect(g.match.p1.input.attackPressed, isFalse);
    });

    test('SKIP: big enough to tap, inside the safe area, on no other button, away from the clock', () {
      for (final (size, safe) in [(phone, notch), (const Size(667, 375), EdgeInsets.zero), (const Size(932, 430), notch), (const Size(750, 342), notch)]) {
        final l = TouchLayout(size, safe);
        expect((l.skipRect.width, l.skipRect.height), (TouchLayout.skipWidth, TouchLayout.skipHeight));
        expect(l.skipRect.height, greaterThanOrEqualTo(44));
        final rects = l.drawnRects(TouchAction.getIn, skipShown: true);
        final area = Rect.fromLTRB(safe.left, safe.top, size.width - safe.right, size.height - safe.bottom);
        for (final MapEntry(key: name, value: r) in rects.entries) {
          expect(area.contains(r.topLeft) && area.contains(r.bottomRight), isTrue, reason: '$name on $size');
          if (name != 'skip') expect(r.overlaps(rects['skip']!.inflate(TouchLayout.hitMargin)), isFalse, reason: '$name on $size');
        }
        // Right of the clock (its "30" is about 60 view px wide, centred).
        final scale = [size.width / 1280, size.height / 720].reduce((a, b) => a < b ? a : b);
        expect(l.skipRect.left, greaterThan(size.width / 2 + 40 * scale));
      }
    });
  });

  group('a fresh press only', () {
    testWithGame<FighterGame>('Enter still held from the menu (choosing 1 PLAYER) doesn\'t skip; a new press does', newGame, (g) async {
      await g.ready();
      g.onKeyEvent(keyDown(LogicalKeyboardKey.keyD), {LogicalKeyboardKey.keyD});
      g.onKeyEvent(keyUp(LogicalKeyboardKey.keyD), {});
      go(g, 0.1);
      expect(g.flow.screen, Screen.mainMenu);
      go(g, ScreenFlow.keyGuardTime + dt);
      pickMenu(g.flow, MenuItem.survival, choose: false);
      g.onKeyEvent(keyDown(enter), {enter}); // 1 PLAYER
      expect(g.match.mode, GameMode.survival);
      // Held on (the keyboard repeats it) through the countdown and into the warm-up.
      for (var t = 0.0; t < MatchController.countdownTime + 2; t += dt) {
        g.onKeyEvent(keyRepeat(enter), {enter});
        g.update(dt);
      }
      expect((g.match.inWarmUp, g.match.phase), (true, MatchPhase.fighting));
      g.onKeyEvent(keyUp(enter), {});
      g.onKeyEvent(keyDown(enter), {enter});
      expectFight(g);
    });

    testWithGame<FighterGame>('Share pressed in the countdown and held into the warm-up doesn\'t skip; a new press does', newGame, (g) async {
      await g.ready();
      final pad = FakePad(0);
      plugged.add(pad);
      go(g, dt);
      g.match.labStartMatch(GameMode.survival);
      g.flow.labFollowMatch();
      go(g, 0.5);
      expect(g.match.phase, MatchPhase.countdown);
      pad.press(PadButton.share);
      go(g, MatchController.countdownTime + 1);
      expect((g.match.inWarmUp, g.match.phase), (true, MatchPhase.fighting));
      pad.release(PadButton.share);
      go(g, dt);
      pad.press(PadButton.share);
      go(g, dt);
      expectFight(g);
    });
  });

  group('at any moment of the warm-up', () {
    testWithGame<FighterGame>('knocked out (doesn\'t count), and getting up: up at the start, "FIGHT!"', newGame, (g) async {
      await warmUp(g);
      g.match.p1.takeHit(cause: KoCause.airStrike);
      go(g, 0.5);
      expect(g.match.p1.state, FighterState.defeated);
      g.onKeyEvent(keyDown(enter), {enter});
      expectFight(g);
      expect((g.match.run.beaten, g.match.lastRoundWinner), (0, 0));
    });

    testWithGame<FighterGame>('just back up and blinking; in the air', newGame, (g) async {
      await warmUp(g);
      final p1 = g.match.p1;
      p1.takeHit(cause: KoCause.airStrike);
      for (var t = 0.0; p1.state == FighterState.defeated && t < 5; t += dt) {
        g.update(dt);
      }
      expect(p1.canBeHit, isFalse);
      g.onKeyEvent(keyDown(enter), {enter});
      expectFight(g);
      expect(p1.canBeHit, isTrue);
      g.onKeyEvent(keyUp(enter), {});
      // A new run, in the air this time.
      g.match.labStartMatch(GameMode.survival);
      go(g, MatchController.countdownTime + 1);
      p1.input.jumpPressed = true;
      go(g, 0.15);
      expect(p1.isAirborne, isTrue);
      g.onKeyEvent(keyDown(enter), {enter});
      expectFight(g);
      expect(p1.isAirborne, isFalse);
    });

    testWithGame<FighterGame>('inside a station, and flying its missile: out, the missile gone, the booth ready', newGame, (g) async {
      await warmUp(g);
      final m = g.match, s = m.stations.all.single;
      expect(s.station.kind, StationKind.missile);
      expect(m.stations.labEnter(m.p1, StationKind.missile), isTrue);
      go(g, 0.2);
      m.p1.input.attackPressed = true; // launch
      go(g, dt);
      expect(s.missile, isNotNull, reason: 'flying');
      g.onKeyEvent(keyDown(enter), {enter});
      expectFight(g);
      expect((s.missile, s.user, s.ready), (null, null, true));
    });

    testWithGame<FighterGame>('held controls as at the normal end: moving follows at once, attack waits for a new press', newGame, (g) async {
      await warmUp(g);
      const d = LogicalKeyboardKey.keyD, f = LogicalKeyboardKey.keyF;
      g.onKeyEvent(keyDown(d), {d});
      g.onKeyEvent(keyDown(f), {d, f});
      g.onKeyEvent(keyDown(enter), {d, f, enter});
      expectFight(g);
      final input = g.match.p1.input;
      expect((input.right, input.attack, input.attackPressed), (true, false, false));
    });
  });

  group('nothing happens', () {
    testWithGame<FighterGame>('in the countdown; paused; in "Still there?"; twice: not in the "FIGHT!" countdown nor the real fight', newGame, (g) async {
      await g.ready();
      g.match.labStartMatch(GameMode.survival);
      g.flow.labFollowMatch();
      go(g, 0.5);
      expect((g.match.phase, g.canSkipWarmUp), (MatchPhase.countdown, false));
      g.onKeyEvent(keyDown(enter), {enter});
      g.onKeyEvent(keyUp(enter), {});
      go(g, MatchController.countdownTime);
      expect(g.match.inWarmUp, isTrue);
      expect(g.match.warmUpLeft, greaterThan(EasyFights.warmUpTime - 0.6), reason: 'the countdown: still the whole warm-up');
      // Paused.
      g.flow.handleKey(FlowKey.back);
      expect(g.flow.screen, Screen.paused);
      final left = g.match.warmUpLeft;
      g.onKeyEvent(keyDown(enter), {enter}); // (Enter on the pause box chooses RESUME)
      g.onKeyEvent(keyUp(enter), {});
      expect(g.match.warmUpLeft, left);
      expect(g.match.inWarmUp, isTrue);
      if (g.flow.screen == Screen.paused) g.flow.handleKey(FlowKey.back);
      expect(g.flow.screen, Screen.playing);
      // "Still there?".
      g.flow.staff.nextIdleSeconds(); // 60 -> 20
      go(g, 20.5);
      expect((g.flow.screen, g.canSkipWarmUp, g.skipHint), (Screen.stillThere, false, null));
      final plug = FakePad(0);
      plugged.add(plug);
      go(g, dt);
      plug.press(PadButton.share); // (any press answers "Still there?": it doesn't skip too)
      go(g, dt);
      expect(g.flow.screen, Screen.playing);
      expect(g.match.inWarmUp, isTrue);
      plug.release(PadButton.share);
      go(g, dt);
      g.flow.staff.reset();
      // Skipped; pressed again in the "FIGHT!" countdown and in the real fight: nothing more.
      g.onKeyEvent(keyDown(enter), {enter});
      g.onKeyEvent(keyUp(enter), {});
      expectFight(g);
      final timer = g.match.phaseTimer;
      g.onKeyEvent(keyDown(enter), {enter});
      g.onKeyEvent(keyUp(enter), {});
      expect((g.match.phase, g.match.phaseTimer, g.match.roundTimeLeft), (MatchPhase.countdown, timer, MatchController.roundTime));
      go(g, MatchController.countdownTime / 2 + 1);
      final clock = g.match.roundTimeLeft;
      plug.press(PadButton.share);
      g.onKeyEvent(keyDown(enter), {enter});
      go(g, dt);
      expect(g.match.phase, MatchPhase.fighting);
      expect(g.match.roundTimeLeft, inExclusiveRange(clock - 0.1, clock), reason: 'the clock runs on');
    });

    testWithGame<FighterGame>('fights 2 and 3, and the staff panel\'s WARM-UP off: no warm-up, nothing to skip', newGame, (g) async {
      await g.ready();
      for (final opponent in [2, 3]) {
        g.match.labStartMatch(GameMode.survival, opponent: opponent);
        g.flow.labFollowMatch();
        go(g, MatchController.countdownTime + 1);
        final clock = g.match.roundTimeLeft;
        g.onKeyEvent(keyDown(enter), {enter});
        g.onKeyEvent(keyUp(enter), {});
        go(g, dt);
        expect((g.match.phase, g.skipHint, g.match.inWarmUp), (MatchPhase.fighting, null, false), reason: 'fight $opponent');
        expect(g.match.roundTimeLeft, inExclusiveRange(clock - 0.1, clock), reason: 'fight $opponent: the clock runs on');
      }
      g.flow.staff.toggleWarmUp();
      g.staffWarmUp();
      g.flow.staff.toggleWarmUp(); // (back to its default for the other tests' store)
      g.match
        ..warmUpOn = false
        ..labStartMatch(GameMode.survival);
      go(g, MatchController.countdownTime + 1);
      expect((g.match.inWarmUp, g.canSkipWarmUp), (false, false));
    });

    testWithGame<FighterGame>('2 PLAYERS, PARTY and the demo', newGame, (g) async {
      await g.ready();
      g.match.startDemo();
      go(g, MatchController.countdownTime + 1);
      expect((g.match.demo, g.match.inWarmUp, g.match.canSkipWarmUp, g.canSkipWarmUp, g.match.skipWarmUp()), (true, false, false, false, false));
      g.match.stopDemo();
      for (final mode in [GameMode.twoPlayer, GameMode.party]) {
        g.match.labStartMatch(mode);
        g.flow.labFollowMatch();
        go(g, MatchController.countdownTime + 1);
        final clock = g.match.roundTimeLeft;
        expect((g.match.inWarmUp, g.canSkipWarmUp), (false, false), reason: '$mode');
        g.onKeyEvent(keyDown(enter), {enter});
        g.onKeyEvent(keyUp(enter), {});
        go(g, dt);
        expect(g.match.phase, MatchPhase.fighting, reason: '$mode');
        expect(g.match.roundTimeLeft, inExclusiveRange(clock - 0.1, clock), reason: '$mode: the clock runs on');
      }
    });
  });

  group('the "Skip" line', () {
    testWithGame<FighterGame>('"Skip" and the chip of what was pressed last: Enter, or the controller\'s own name; only SKIP on a phone; gone when paused', newGame, (g) async {
      await warmUp(g);
      g.onKeyEvent(keyDown(LogicalKeyboardKey.keyD), {LogicalKeyboardKey.keyD});
      g.onKeyEvent(keyUp(LogicalKeyboardKey.keyD), {});
      expect(g.skipHint!.single.$1, chips('Enter'));
      expect(g.skipHint!.single.$2, FighterGame.warmUpGreen);
      for (final (id, shown) in [
        ('DualSense Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)', 'SHARE'),
        ('Xbox Wireless Controller (STANDARD GAMEPAD Vendor: 045e Product: 0b13)', 'View'),
        ('Pro Controller (STANDARD GAMEPAD Vendor: 057e Product: 2009)', KeyChips.minus),
      ]) {
        plugged
          ..clear()
          ..add(FakePad(0, id: id));
        go(g, dt);
        plugged.single.press(PadButton.triangle); // (block: a press)
        go(g, dt);
        plugged.single.release(PadButton.triangle);
        go(g, dt);
        expect(g.skipHint!.single.$1, chips('Share'), reason: id);
        expect(KeyChips.label('Share'), shown, reason: id);
      }
      // Back to the keyboard.
      g.onKeyEvent(keyDown(LogicalKeyboardKey.keyD), {LogicalKeyboardKey.keyD});
      g.onKeyEvent(keyUp(LogicalKeyboardKey.keyD), {});
      expect(g.skipHint!.single.$1.last, const KeyPart('Enter'));
      // Paused: not shown.
      g.flow.handleKey(FlowKey.back);
      expect(g.skipHint, isNull);
      g.flow.handleKey(FlowKey.back);
      expect(g.skipHint, isNotNull);
      // A finger: only the phone's SKIP button.
      g.touchLayout = TouchLayout(phone, notch);
      g.lastInput = InputKind.touch;
      go(g, dt);
      expect((g.touchControlsShown, g.skipHint, g.touch.skipShown), (true, null, true));
    });

    test('the chips: SHARE on a PlayStation pad, View on an Xbox pad, minus on a Nintendo pad; other chips as before', () {
      expect((KeyChips.label('Share', PadStyle.playStation), KeyChips.label('Share', PadStyle.xbox), KeyChips.label('Share', PadStyle.nintendo)), ('SHARE', 'View', KeyChips.minus));
      expect((KeyChips.label('Options', PadStyle.playStation), KeyChips.label('Options', PadStyle.xbox), KeyChips.label('Options', PadStyle.nintendo)), ('OPTIONS', 'Menu', '+'));
      expect(Gamepads.actionsOf(PadSnapshot(index: 0, buttons: [for (var i = 0; i < 18; i++) i == PadButton.share])), {PadAction.skip});
      expect(Gamepads.actionsOf(PadSnapshot(index: 0, buttons: [for (var i = 0; i < 18; i++) i == PadButton.touchpad])), isEmpty);
    });
  });
}
