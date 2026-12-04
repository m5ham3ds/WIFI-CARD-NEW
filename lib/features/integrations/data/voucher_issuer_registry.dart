import '../../routers/domain/router_profile.dart';
import '../domain/router_voucher_issuer.dart';

/// Stores independent router voucher-issuance adapters.
/// The base application intentionally registers no vendor adapter by default.
class VoucherIssuerRegistry {
  final Map<String, RouterVoucherIssuer> _issuers = {};

  List<RouterVoucherIssuer> get issuers =>
      List.unmodifiable(_issuers.values);

  void register(RouterVoucherIssuer issuer) {
    final id = issuer.id.trim();
    if (id.isEmpty) throw ArgumentError.value(issuer.id, 'issuer.id');
    if (_issuers.containsKey(id)) {
      throw StateError('A voucher issuer with this id is already registered.');
    }
    _issuers[id] = issuer;
  }

  bool unregister(String id) => _issuers.remove(id) != null;

  RouterVoucherIssuer? forProfile(RouterProfile profile) {
    final matches = _issuers.values
        .where((issuer) => issuer.supports(profile))
        .toList(growable: false);
    if (matches.length > 1) {
      throw StateError(
        'More than one voucher issuer supports this router profile.',
      );
    }
    return matches.isEmpty ? null : matches.single;
  }
}
