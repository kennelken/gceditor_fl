enum LogLevel {
  debug,
  log,
  warning,
  error,
  assertion,
  critical,
}

/// Log entry point for the code shared between the application and the headless tools.
///
/// The model layer must not depend on Flutter, so it can not write to `logStateProvider` directly.
abstract class AppLog {
  static void Function(LogLevel level, String message) handler = _printMessage;

  static void add(LogLevel level, String message) => handler(level, message);

  static void _printMessage(LogLevel level, String message) => print('$level: $message');
}
