import 'leaderboard.dart' show ScoreStore, writeChecked;
import 'screens.dart' show MenuItem;

/// What the staff panel (the small STAFF button on the main menu, mouse only) can change, kept on this computer. Plain
/// rules, no drawing. With everything at its default the game plays as if there were no panel. (A new option is one
/// more value here, its key, and a line in [reset].)
class StaffSettings {
  StaffSettings([this._store]) {
    final saved = _read(hiddenKey)?.split(',') ?? const [];
    _hidden.addAll(canHide.where((item) => saved.contains(item.name)));
    if (_modes.every(_hidden.contains)) _hidden.clear(); // (never a menu with nothing to play)
    _simpleFights = _read(simpleKey) == 'on';
    _warmUp = _read(warmUpKey) != 'off';
    _idleSeconds = _savedNumber(idleKey, idleChoices);
    _partyWins = _savedNumber(partyKey, partyChoices);
  }

  // --- Where they are kept ---
  static const String hiddenKey = 'rf_menu_hidden'; // the hidden menu lines, by name, with commas between
  static const String simpleKey = 'rf_simple_fights'; // 'on' or 'off'
  static const String warmUpKey = 'rf_warm_up'; // 'on' or 'off' (on unless it says off)
  static const String idleKey = 'rf_idle_seconds';
  static const String partyKey = 'rf_party_wins';

  /// The lines the panel has a tick box for, top to bottom: every line of the main menu. (A line not named in an older
  /// saved choice shows.)
  static const List<MenuItem> canHide = [MenuItem.survival, MenuItem.twoPlayer, MenuItem.party, MenuItem.howToPlay, MenuItem.leaderboard, MenuItem.settings];
  static const List<MenuItem> _modes = [MenuItem.survival, MenuItem.twoPlayer, MenuItem.party];

  /// The choices a click goes through, round and round. The first one is the default.
  static const List<int> idleChoices = [60, 20, 30, 45];
  static const List<int> partyChoices = [3, 2];

  final ScoreStore? _store;
  final Set<MenuItem> _hidden = {};
  bool _simpleFights = false;
  bool _warmUp = true;
  int _idleSeconds = idleChoices.first, _partyWins = partyChoices.first;

  /// The last save didn't stick (the browser's storage is blocked or full): the choices live on only until the page
  /// is closed.
  bool get saveFailed => _saveFailed;
  bool _saveFailed = false;

  bool isShown(MenuItem item) => !_hidden.contains(item);

  /// The main menu's lines now, top to bottom.
  List<MenuItem> get menuItems => [for (final item in MenuItem.values) if (isShown(item)) item];

  /// No items, no stations, only the easy arenas (see Arenas.isEasy).
  bool get simpleFights => _simpleFights;

  /// 1 PLAYER's fight 1 starts with a warm-up (see EasyFights). On by default. From the next run.
  bool get warmUp => _warmUp;

  /// Seconds without a key before the game goes back to the title (in a match: before "Still there?").
  int get idleSeconds => _idleSeconds;

  /// PARTY: how many round wins make a match win.
  int get partyWins => _partyWins;

  /// Show or hide [item]. False: it is the last game mode showing, so it stays.
  bool toggle(MenuItem item) {
    if (!canHide.contains(item)) return false;
    if (isShown(item)) {
      if (_modes.contains(item) && _modes.where(isShown).length == 1) return false;
      _hidden.add(item);
    } else {
      _hidden.remove(item);
    }
    _save();
    return true;
  }

  void toggleSimpleFights() {
    _simpleFights = !_simpleFights;
    _save();
  }

  void toggleWarmUp() {
    _warmUp = !_warmUp;
    _save();
  }

  void nextIdleSeconds() {
    _idleSeconds = _after(_idleSeconds, idleChoices);
    _save();
  }

  void nextPartyWins() {
    _partyWins = _after(_partyWins, partyChoices);
    _save();
  }

  /// Everything back to how it was at the start.
  void reset() {
    _hidden.clear();
    _simpleFights = false;
    _warmUp = true;
    _idleSeconds = idleChoices.first;
    _partyWins = partyChoices.first;
    _save();
  }

  static int _after(int now, List<int> choices) => choices[(choices.indexOf(now) + 1) % choices.length];

  /// The saved number, or the default when it isn't one of [choices].
  int _savedNumber(String key, List<int> choices) {
    final n = int.tryParse(_read(key) ?? '');
    return choices.contains(n) ? n! : choices.first;
  }

  /// The saved value under [key] (null: none, or the store can't be read).
  String? _read(String key) {
    try {
      return _store?.read(key);
    } catch (_) {
      return null;
    }
  }

  void _save() {
    final store = _store;
    if (store == null) return; // (kept in memory only: nothing to fail)
    final values = {
      hiddenKey: [for (final item in canHide) if (!isShown(item)) item.name].join(','),
      simpleKey: _simpleFights ? 'on' : 'off',
      warmUpKey: _warmUp ? 'on' : 'off',
      idleKey: '$_idleSeconds',
      partyKey: '$_partyWins',
    };
    var ok = true;
    for (final MapEntry(:key, :value) in values.entries) {
      ok = writeChecked(store, key, value) && ok;
    }
    _saveFailed = !ok;
  }
}
