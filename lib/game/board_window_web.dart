import 'package:web/web.dart' as web;

web.Window? _board; // the window opened last

/// Open the second-screen board in a window of its own, or bring it to the front if it is open already. Must run
/// inside a click (browsers block it otherwise). False: the browser blocked it.
bool openBoardWindow() {
  try {
    final open = _board;
    if (open != null && !open.closed) {
      open.focus();
      return true;
    }
    // This page's own address with ?board, so it works on the live site, on QA and on this computer. The size makes
    // it a real window, not a tab (a hidden tab pauses); the name makes a second click reuse it, even after a reload.
    final address = Uri.base.replace(query: 'board').removeFragment();
    _board = web.window.open('$address', 'folded-fighters-board', 'popup=yes,width=1280,height=720');
    return _board != null;
  } catch (_) {
    return false;
  }
}
