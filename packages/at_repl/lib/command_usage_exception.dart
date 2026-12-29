class CommandUsageException implements Exception {
  final String message;

  const CommandUsageException(this.message);

  @override
  String toString() => message;
}
