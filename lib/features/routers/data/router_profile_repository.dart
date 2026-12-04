import '../domain/router_profile.dart';

class RouterCredentialCleanupException implements Exception {
  const RouterCredentialCleanupException();

  @override
  String toString() =>
      'The router profile was deleted, but its saved credential could not be removed.';
}

abstract interface class RouterProfileRepository {
  Future<List<RouterProfile>> getAll();
  Future<RouterProfile?> getById(String id);
  Future<void> save(RouterProfile profile);
  Future<void> delete(String id);
}
