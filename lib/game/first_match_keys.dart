import 'dart:ui';

import 'controls.dart' show Move;
import 'gamepad.dart' show PadStyle;
import 'key_chips.dart';

// New players' keys: in the first round of the first match after the page opens (1 PLAYER or 2 PLAYERS), a small row
// of key chips for each human player in the floor band at the bottom, on their side: move, jump, attack, block, dash.
// The same labels as How to Play (that player's keys, or the controller's buttons). Pause too: at the end of the row
// with one human player; with two, once, in the middle between their rows (each device's pause button once: Esc, and
// Options / Menu / + for a controller). Shown from the start of the countdown until a few seconds into the fight, then
// it fades out. Never on touch (the buttons are on the screen, the pause button too), in the demo, in PARTY 2-4 or in
// later rounds. Plain rules here; FighterGame draws it.

/// One human player's row: who, what it says, its controller's labels (null: keys), and the middle of the row.
typedef KeyRow = ({int player, List<KeyGroup> groups, PadStyle? pad, double x});

/// One device's pause button in the shared pause hint: the button ('Esc', or 'Options' in [pad]'s names; null: a key).
typedef PausePart = ({String button, PadStyle? pad});

/// The shared pause hint between two rows: each device's button once, and the middle of the hint.
typedef PauseHint = ({List<PausePart> parts, double x});

abstract final class FirstMatchKeys {
  // --- Tuning numbers ---
  static const double showFor = 4; // seconds into the fight it stays...
  static const double fadeTime = 0.5; // ...then fades out over this long
  static const double size = 16; // the chips' text size
  static const double y = 676; // the middle of the rows: in the floor band at the bottom, over the corner labels (DEV, the version)
  static const double sideX = 320; // one row's middle: a quarter of the screen in from its side
  static const double edge = 32; // two rows: each strip this far in from its screen edge (the pause hint between them)
  static const double backPadX = 12, backPadY = 6; // the dark strip behind a row: this much bigger than its chips
  static const Color back = Color(0xB80A1422); // (the How to Play cards' dark, a bit see-through)
  static const Color pauseColour = Color(0xFFB0BEC5); // the shared pause hint: nobody's colour (the game's grey)

  /// The moves in each row, in order (then pause, in a row of its own player's).
  static const moves = [Move.move, Move.jump, Move.attack, Move.block, Move.dash];

  /// How much of the rows shows now: all of it through the countdown and for [showFor] seconds of the fight, then
  /// fading over [fadeTime]; [countdown] / [fighting]: the round's phase, [fightAge]: seconds since FIGHT!.
  static double opacity({required bool countdown, required bool fighting, required double fightAge}) {
    if (countdown) return 1;
    if (!fighting) return 0;
    return (1 - (fightAge - showFor) / fadeTime).clamp(0.0, 1.0);
  }

  /// A player's row in [colour]: each move's chips, then its word ("move", "jump"...), and [pause] at the end (one
  /// human player). [keys]: that player's keys for each move (How to Play's: A D, W, F...); null: the controller's
  /// buttons (stick, Cross, Square...).
  static List<KeyGroup> row(Color colour, {List<String> Function(Move m)? keys, bool pause = false}) => [
        for (final m in [...moves, if (pause) Move.pause]) ([...KeyChips.chips(keys == null ? [m.pad] : keys(m)), KeyPart.text(m.short)], colour),
      ];

  /// Where player [player]'s row sits alone (1 PLAYER, or 2 PLAYERS against the CPU): player 1 on the left.
  static double xFor(int player) => player == 1 ? sideX : 1280 - sideX;

  /// A dark strip's width: [groups] in [pad]'s names (null: as they are) and the padding either side.
  static double stripWidth(List<KeyGroup> groups, PadStyle? pad) => _in(pad, () => KeyChips.width(groups, size)) + 2 * backPadX;

  /// Each device's pause button once, for the shared pause hint: Esc if anyone plays with keys, then each controller
  /// style's Options (in its own names).
  static List<PausePart> pauseParts(List<KeyRow> rows) => [
        if (rows.any((r) => r.pad == null)) (button: Move.pause.p1.first, pad: null),
        for (final style in PadStyle.values)
          if (rows.any((r) => r.pad == style)) (button: Move.pause.pad, pad: style),
      ];

  /// The shared pause hint's pieces, in order: each button as a chip ("/" between), then "pause".
  static List<(KeyPart, PadStyle?)> _pausePieces(List<PausePart> parts) => [
        for (final (i, p) in parts.indexed) ...[
          if (i > 0) (const KeyPart.text('/'), null),
          (KeyPart(p.button), p.pad),
        ],
        (KeyPart.text(Move.pause.short), null),
      ];

  /// The shared pause hint's strip width.
  static double pauseWidth(List<PausePart> parts) {
    final pieces = _pausePieces(parts);
    var w = (pieces.length - 1) * KeyChips.partGap;
    for (final (p, pad) in pieces) {
      w += _in(pad, () => KeyChips.width([([p], pauseColour)], size));
    }
    return w + 2 * backPadX;
  }

  /// Two players' rows: each strip [edge] in from its own side, and the pause hint in the middle between them.
  static (List<KeyRow>, PauseHint) spread(List<KeyRow> rows) {
    final left = rows.first, right = rows.last;
    final lw = stripWidth(left.groups, left.pad), rw = stripWidth(right.groups, right.pad);
    final placed = [
      (player: left.player, groups: left.groups, pad: left.pad, x: edge + lw / 2),
      (player: right.player, groups: right.groups, pad: right.pad, x: 1280 - edge - rw / 2),
    ];
    return (placed, (parts: pauseParts(rows), x: (edge + lw + 1280 - edge - rw) / 2));
  }

  /// Draw [rows] (and the shared [pause] hint, if any) at [opacity] (a dark strip behind each, so they read over any floor).
  static void draw(Canvas canvas, List<KeyRow> rows, double opacity, {PauseHint? pause}) {
    if (opacity <= 0 || rows.isEmpty) return;
    canvas.saveLayer(Rect.fromLTRB(0, y - 40, 1280, y + 40), Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    final h = KeyChips.chipHeight(size);
    void strip(double x, double w) => canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: w, height: h + 2 * backPadY), const Radius.circular(10)), Paint()..color = back);
    for (final r in rows) {
      strip(r.x, stripWidth(r.groups, r.pad));
      _in(r.pad, () => KeyChips.draw(canvas, r.groups, r.x, y, size));
    }
    if (pause != null) {
      final w = pauseWidth(pause.parts);
      strip(pause.x, w);
      var left = pause.x - w / 2 + backPadX;
      for (final (p, pad) in _pausePieces(pause.parts)) {
        final g = [([p], pauseColour)];
        _in(pad, () => KeyChips.draw(canvas, g, left, y, size, centred: false));
        left += _in(pad, () => KeyChips.width(g, size)) + KeyChips.partGap;
      }
    }
    canvas.restore();
  }

  /// [f] with the controller chips in [pad]'s names (null: as they are now), then back.
  static T _in<T>(PadStyle? pad, T Function() f) {
    final before = KeyChips.style;
    KeyChips.style = pad ?? before;
    try {
      return f();
    } finally {
      KeyChips.style = before;
    }
  }
}
