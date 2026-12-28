/// An expected failure that is reported to the agent as is, without a stack trace.
class McpError implements Exception {
  final String message;

  McpError(this.message);

  @override
  String toString() => message;
}
