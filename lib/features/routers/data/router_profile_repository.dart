import '../domain/router_profile.dart';

abstract interface class RouterProfileRepository {
  Future<List<RouterProfile>> getAll();
  Future<RouterProfile?> getById(String id);
  Future<void> save(RouterProfile profile);
  Future<void> delete(String id);
}
