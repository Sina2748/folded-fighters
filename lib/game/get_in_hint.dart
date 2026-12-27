import 'dart:ui';

import 'controls.dart' show Move;
import 'gamepad.dart' show PadStyle;
import 'key_chips.dart';

// Show players how to get into a station: above a ready booth, a small dark paper label with the key chip of each
// human player standing in front of it who could get in right now, in the middle of "HOLD ... TO GET IN". The same size on screen at
// every zoom. Plain rules and the label's drawing (each label is drawn once into a picture and kept); FighterGame
// decides who stands where.

/// Whose key a chip shows: player 1's keys (S), player 2's keys (Down), or a controller (its down button).
enum GetInKey { keysA, keysB, pad }

abstract final class GetInHint {
  // --- Tuning numbers ---
  static const int maxGetIns = 2; // a player who got into a station this often in a match (or 1 PLAYER run) sees no more hints
  static const double fadeInTime = 0.15; // seconds to fade in (it goes at once)
  static const double size = 18; // the text's size on screen (view px), at every zoom
  static const double padX = 10, padY = 6; // the label's room around its chips and words
  static const double gap = 8; // world px between the label and whatever is under it
  static const double hudBand = 130; // view px at the top of the screen kept clear (the names, timer and round pips)
  static const double ringRadius = 13; // the recharge ring's (station_art.dart): the label stays above it
  static const String before = 'HOLD', after = 'TO GET IN'; // the words either side of the chips
  static const Color back = Color(0xE6122030); // dark paper, a little see-through
  static const Color edge = Color(0xFF52627A);
  static const Color text = Color(0xFFF3EAD6); // cream

  /// Labels drawn so far (the tests: none is drawn again once made).
  static int made = 0;

  static final Map<int, (Picture, Size)> _labels = {};
  static final Paint _fade = Paint();

  /// A number for the label with [keys] (in player order, up to four) and the controller look [style]: one per label.
  static int code(List<GetInKey> keys, PadStyle style) {
    var c = 0;
    for (var i = keys.length - 1; i >= 0; i--) {
      c = c * 4 + keys[i].index + 1;
    }
    return c == 0 ? 0 : c + 256 * style.index;
  }

  /// The keys a label [code] shows, in order (the tests, and drawing it the first time).
  static List<GetInKey> keysOf(int code) {
    final out = <GetInKey>[];
    for (var c = code % 256; c > 0; c ~/= 4) {
      out.add(GetInKey.values[c % 4 - 1]);
    }
    return out;
  }

  /// The chip's key for [k] (How to Play's own: Move.getIn).
  static String chipOf(GetInKey k) => switch (k) {
        GetInKey.keysA => Move.getIn.p1.first,
        GetInKey.keysB => Move.getIn.p2.first,
        GetInKey.pad => Move.getIn.pad,
      };

  /// What label [code] says: "HOLD", its key chips side by side, "TO GET IN".
  static List<KeyPart> parts(int code) => [const KeyPart.text(before), for (final k in keysOf(code)) KeyPart(chipOf(k)), const KeyPart.text(after)];

  /// The label for [code] and its size in view px, its origin at the middle of its bottom edge (made the first time).
  static (Picture, Size) label(int code) => _labels.putIfAbsent(code, () => _draw(code));

  static (Picture, Size) _draw(int code) {
    made++;
    final style = PadStyle.values[code ~/ 256];
    final groups = <KeyGroup>[(parts(code), text)];
    final before = KeyChips.style;
    KeyChips.style = style; // (a controller chip in this pad's own name)
    final w = KeyChips.width(groups, size) + 2 * padX, h = KeyChips.chipHeight(size) + 2 * padY;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final box = RRect.fromRectAndRadius(Rect.fromLTWH(-w / 2, -h, w, h), const Radius.circular(8));
    canvas.drawRRect(box.shift(const Offset(2, 3)), Paint()..color = const Color(0x66000000)); // a hard paper shadow
    canvas.drawRRect(box, Paint()..color = back);
    canvas.drawRRect(
        box,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    KeyChips.draw(canvas, groups, 0, -h / 2, size);
    KeyChips.style = before;
    return (recorder.endRecording(), Size(w, h));
  }

  /// Where the label's bottom middle goes (world px) over the booth whose top is [boothTop] and middle [x], with a
  /// fighter's head at [headTop] in front of it: above both and above the recharge ring's place, but never into the
  /// [hudBand] at the top of the screen ([visibleTop]: the world y at the screen's top; [zoom]: the camera's).
  static Offset at({required double x, required double boothTop, required double headTop, required double ringY, required double labelHeight, required double visibleTop, required double zoom}) {
    var bottom = [boothTop, headTop, ringY - ringRadius].reduce((a, b) => a < b ? a : b) - gap;
    final top = bottom - labelHeight / zoom, lowest = visibleTop + hudBand / zoom;
    if (top < lowest) bottom += lowest - top;
    return Offset(x, bottom);
  }

  /// Draw label [code] with its bottom middle at [at] (world px), 1 / [zoom] the size (so the same on screen), at
  /// [opacity].
  static void draw(Canvas canvas, int code, Offset at, double zoom, double opacity) {
    if (opacity <= 0 || code == 0) return;
    final (picture, _) = label(code);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(1 / zoom);
    if (opacity < 1) canvas.saveLayer(null, _fade..color = Color.fromRGBO(0, 0, 0, opacity));
    canvas.drawPicture(picture);
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }
}
