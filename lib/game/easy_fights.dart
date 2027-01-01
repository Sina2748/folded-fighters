import 'arena.dart' show StationKind;

// 1 PLAYER's first fights of every run (MatchController.easyFirstFights: opponents 1 to 3), made easier so new players
// can try the moves, the weapons and the stations. All the numbers in one place, to tune them. (How often the CPU
// attacks there is CpuLevel.calmFights.)
//
// Fight 1 starts with a WARM-UP (the staff panel can turn it off; only in the first run after choosing 1 PLAYER on the
// main menu, until it is finished or skipped: MatchController.warmUpDone): nobody can be knocked out for real (a knockout
// looks and sounds as usual, then the fighter gets back up), the CPU only strolls about and blocks now and then, items
// come more often and a station is ready again soon after use (a broken booth is whole again as soon). The round's clock doesn't run: "WARM-UP" shows its own
// countdown where the clock is. Then everyone goes back to their starts, "FIGHT!", and the 60 seconds start.
// In all three fights (outside the warm-up) the CPU only punches, and items come more often.
// Each run's three fights have one station of each kind, in [stationOrder]. Plain rules; the match and the CPU use
// them.

abstract final class EasyFights {
  // --- The warm-up (fight 1) ---
  static const double warmUpTime = 30; // seconds of warm-up before the real fight
  static const double getUpTime = 1.5; // a fighter knocked out in the warm-up gets back up after this long...
  static const double safeTime = 1.5; // ...and can't be hit for this long after (they blink)
  static const double safeBlink = 0.1; // (the blink: shown and hidden this long each)
  static const double getUpKeepAway = 400; // they get up at their own start, or else the safe spot furthest from the others
  static const double getUpMineKeep = 40; // (safe: at least this far outside every mine's trigger area, Mine.triggerHalfWidth...)
  static const double getUpHazardKeep = 120; // (...and this far from gasoline, a pit or the sea; nowhere safe: mines and gasoline there are cleared)
  static const double warmUpItems = 3; // items come this many times as often as usual (the limit on the floor stays)
  static const double warmUpRecharge = 3; // a station is ready again this long after use, a broken booth whole again this long after it broke (usually Stations.rechargeTime; broken until the next round)

  // --- The CPU in the warm-up ---
  static const double cpuWalk = 0.5; // it strolls at this part of the usual walking speed...
  static const double cpuBlock = 1 / 3; // ...and blocks this part of the attacks it could block
  static const double strollMinLeg = 250; // it walks to a spot at least this far away...
  static const double strollEdgeKeep = 180; // ...never this close to the world's ends or a wall (no hugging a wall)...
  static const double strollPlayerKeep = 200; // ...nor to the player (and never past them: it can't walk through them)...
  static const double strollPauseMin = 0.3, strollPauseMax = 1.2; // ...stops there a moment (random in between)...
  static const double strollHopChance = 0.15; // ...and hops now and then: this chance each second while it walks
  static const double strollGiveUp = 6; // walking to a spot this long without getting there: it picks another

  // --- Fights 1 to 3, outside the warm-up ---
  static const double easyItems = 2; // items come this many times as often as usual

  // --- The stations: fight 1 has a missile station, fight 2 a quadcopter, fight 3 an air strike ---
  static const List<StationKind> stationOrder = [StationKind.missile, StationKind.quadcopter, StationKind.airStrike];
}
