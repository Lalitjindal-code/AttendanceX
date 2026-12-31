/// Indirection that keeps the database layer from importing the widget
/// service (which itself reads the database — an import cycle).
///
/// Repositories call [request] after a write; the app entry points
/// (main and the widget background callback) register the real refresh.
abstract final class WidgetRefresh {
  WidgetRefresh._();

  /// Registered by the app entry point; null in tests/headless use.
  static void Function()? onDataChanged;

  /// Requests a home-widget refresh. Never throws into a repository
  /// write: a widget failure must not fail the user's save.
  static void request() {
    try {
      onDataChanged?.call();
    } catch (_) {}
  }
}
