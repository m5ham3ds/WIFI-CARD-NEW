/// Masks common secret fields before text is persisted to audit or operation logs.
///
/// Callers should still construct event messages from safe, non-secret values.
/// This is a defence-in-depth filter, not a substitute for data minimization.
abstract final class SensitiveDataRedactor {
  static final RegExp _labelledSecret = RegExp(
    r"""["']?(password|passphrase|token|api[_-]?(?:key|token)|authorization|voucher[_-]?code|card[_-]?code)["']?\s*[:=]\s*("[^"]*"|'[^']*'|[^\s,;]+)""",
    caseSensitive: false,
  );

  static final RegExp _bearerToken = RegExp(
    r'Bearer\s+[^\s,;]+',
    caseSensitive: false,
  );

  static String redact(String input) {
    return input
        .replaceAllMapped(
          _labelledSecret,
          (match) => '${match.group(1)}=[REDACTED]',
        )
        .replaceAll(_bearerToken, 'Bearer [REDACTED]');
  }

  static String? redactJson(String? jsonText) {
    if (jsonText == null) return null;
    return redact(jsonText);
  }
}
