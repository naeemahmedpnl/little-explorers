/// Spacing, radius, elevation and motion tokens (4 dp grid).
abstract final class AppSpacing {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
  static const s8 = 32.0;
  static const s12 = 48.0;

  /// Minimum touch target for any control.
  static const minTouchTarget = 48.0;
}

abstract final class AppRadius {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 22.0;
  static const xl = 28.0;
  static const xxl = 32.0;
}

/// "Clay" elevation: a solid, blur-free offset shadow in the shade colour.
abstract final class AppClay {
  static const sm = 4.0;
  static const md = 6.0;
  static const lg = 8.0;
}

abstract final class AppMotion {
  static const press = Duration(milliseconds: 100);
  static const sheet = Duration(milliseconds: 300);
  static const rise = Duration(milliseconds: 450);
  static const celebrate = Duration(milliseconds: 550);
  static const shake = Duration(milliseconds: 400);
}
