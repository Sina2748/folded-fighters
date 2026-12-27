import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reflex_fighters/game/fighter_game.dart';
import 'package:reflex_fighters/game/leaderboard.dart';
import 'package:reflex_fighters/game/menu_art.dart';
import 'package:reflex_fighters/game/menu_screens.dart';
import 'package:reflex_fighters/game/sounds.dart';
import 'package:reflex_fighters/game/staff_settings.dart';
import 'package:reflex_fighters/game/ui_text.dart';

// The STAFF panel's right-hand rows, in the game's real font: every label fits in its row at 1280 x 720, ending well
// before its value (or the row's end), made a little smaller only when it has to be.

FighterGame newGame() => FighterGame(sounds: Sounds(player: (_, _) async {}, loader: (_) async {}), store: MemoryScoreStore());

void main() {
  setUpAll(() async {
    await (FontLoader(UiText.fontFamily)..addFont(File('assets/fonts/Fredoka-Variable.ttf').readAsBytes().then(ByteData.sublistView))).load();
  });

  testWithGame<FighterGame>('every label fits its row with every value (and with ARE YOU SURE?), never touching the value or the next row',
      newGame, (g) async {
    await g.ready();
    final staff = g.flow.staff;
    final sizes = <String, double>{};
    for (final asking in [false, true]) {
      g.askingToClear = asking;
      for (var idle = 0; idle < StaffSettings.idleChoices.length; idle++) {
        for (var party = 0; party < StaffSettings.partyChoices.length; party++) {
          for (final (i, (_, label, value, _)) in g.menuScreens.staffActions.indexed) {
            final r = MenuLayout.staffAction(i);
            final (left, size) = MenuScreens.staffLabelFit(label, value, r);
            final end = left + MenuText.width(label, size);
            final limit = value is String
                ? r.right - MenuScreens.staffValueInset - MenuText.width(value, MenuScreens.staffTextSize, bold: true) - MenuScreens.staffValueGap
                : r.right - 28;
            expect(end, lessThanOrEqualTo(limit), reason: '$label ($value) at $size');
            expect(size, greaterThanOrEqualTo(MenuScreens.staffTextLeast), reason: label);
            expect(MenuText.layout(label, size, MenuColours.cream).height, lessThan(r.height), reason: '$label: inside its row');
            if (i + 1 < 6) expect(r.bottom, lessThan(MenuLayout.staffAction(i + 1).top), reason: 'rows $i and ${i + 1} apart');
            sizes[label] = size;
          }
          staff.nextPartyWins();
        }
        staff.nextIdleSeconds();
      }
    }
    expect(sizes.keys, containsAll(['PARTY 2-4: FIRST TO WIN', 'BACK TO NORMAL SETTINGS']));
    expect(sizes['SIMPLE FIGHTS'], MenuScreens.staffTextSize, reason: 'short labels keep their size');
    printOnFailure('$sizes');
  });

  testWithGame<FighterGame>('the renamed rows: PARTY 2-4: FIRST TO WIN shows "3 ROUNDS" or "2 ROUNDS"; BACK TO NORMAL SETTINGS', newGame, (g) async {
    await g.ready();
    String? valueOf(String id) => g.menuScreens.staffActions.firstWhere((a) => a.$1 == id).$3 as String?;
    String labelOf(String id) => g.menuScreens.staffActions.firstWhere((a) => a.$1 == id).$2;
    expect((labelOf('staff-party'), valueOf('staff-party')), ('PARTY 2-4: FIRST TO WIN', '3 ROUNDS'));
    g.flow.staff.nextPartyWins();
    expect(valueOf('staff-party'), '2 ROUNDS');
    expect(labelOf('staff-reset'), 'BACK TO NORMAL SETTINGS');
  });
}
