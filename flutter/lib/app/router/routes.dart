/// Route paths. The canvas screen numbers are noted for designers.
abstract final class Routes {
  static const splash = '/'; // 01
  static const welcome = '/welcome'; // 16
  static const setup = '/setup'; // 03 (parent only)
  static const map = '/map'; // 04 · 13 · 27
  static const rewards = '/rewards'; // 21 · 31
  static const complete = '/complete'; // 06
  static const parent = '/parent'; // 07 · 30 (parent only)
  static const parentSettings = '/parent/settings'; // 22

  /// Settings opened from the map's name pill; leaving returns to the map.
  static const parentSettingsFromMap = '/parent/settings?back=map';
  static const parentPrivacy = '/parent/privacy'; // 23
  static const parentOffline = '/parent/offline'; // 24 · 29
  static const parentSignIn = '/parent/sign-in';

  /// Mini-games, outside the worlds.
  static const bubblePop = '/games/bubble-pop';
  static const swipeSort = '/games/swipe-sort';
  static const feedPip = '/games/feed-pip';
  static const wordTrain = '/games/word-train';

  /// Under the map, so leaving a world (or a lesson's "Continue") lands on it.
  static String world(String id) => '/map/world/$id'; // 08 · 17
  static String activity(String id) => '/activity/$id'; // 05 · 09–12

  /// Parent gate (02 · 32) that continues to [next] once solved.
  static String gate({required String next}) => Uri(path: '/gate', queryParameters: {'next': next}).toString();

  static bool isParentOnly(String location) => location == setup || location.startsWith(parent);
}
