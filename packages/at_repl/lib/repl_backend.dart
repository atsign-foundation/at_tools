abstract class ReplBackend {
  Future<List<String>> scan(String? regex);

  Future<String?> get(String atKey);

  Future<bool> put(String atKey, String value);

  Future<bool> delete(String atKey);

  Future<String> notify(String atKey, String value);

  Future<String> executeVerb(String command);

  Stream<Map<String, Object?>> monitor(String regex);

  Future<void> stopMonitor();
}
