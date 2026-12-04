import '../../routers/domain/router_profile.dart';
import '../domain/router_voucher_verifier.dart';

/// Vendor-neutral registry. Empty by default until verified API documentation
/// or an owner-controlled sandbox is supplied.
class VoucherVerifierRegistry {
  final Map<String, RouterVoucherVerifier> _verifiers = {};

  List<RouterVoucherVerifier> get verifiers =>
      List.unmodifiable(_verifiers.values);

  void register(RouterVoucherVerifier verifier) {
    final id = verifier.id.trim();
    if (id.isEmpty) throw ArgumentError.value(verifier.id, 'verifier.id');
    if (_verifiers.containsKey(id)) {
      throw StateError('A verifier with this id is already registered.');
    }
    _verifiers[id] = verifier;
  }

  bool unregister(String id) => _verifiers.remove(id) != null;

  RouterVoucherVerifier? forProfile(RouterProfile profile) {
    final matches = _verifiers.values
        .where((verifier) => verifier.supports(profile))
        .toList(growable: false);
    if (matches.length > 1) {
      throw StateError('More than one verifier supports this router profile.');
    }
    return matches.isEmpty ? null : matches.single;
  }
}
