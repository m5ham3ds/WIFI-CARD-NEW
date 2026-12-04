import '../../routers/domain/router_profile.dart';
import '../domain/router_admin_connector.dart';

/// Holds independently replaceable vendor adapters. The base app registers none.
class IntegrationRegistry {
  final Map<String, RouterAdminConnector> _connectors = {};

  List<RouterAdminConnector> get connectors =>
      List.unmodifiable(_connectors.values);

  void register(RouterAdminConnector connector) {
    final id = connector.id.trim();
    if (id.isEmpty) throw ArgumentError.value(connector.id, 'connector.id');
    if (_connectors.containsKey(id)) {
      throw StateError('An integration connector with this id is registered.');
    }
    _connectors[id] = connector;
  }

  bool unregister(String id) => _connectors.remove(id) != null;

  RouterAdminConnector? forProfile(RouterProfile profile) {
    for (final connector in _connectors.values) {
      if (connector.supports(profile)) return connector;
    }
    return null;
  }
}
