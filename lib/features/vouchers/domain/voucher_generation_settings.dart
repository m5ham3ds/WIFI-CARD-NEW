class VoucherGenerationSettings {
  const VoucherGenerationSettings({
    required this.routerProfileId,
    required this.prefix,
    required this.codeLength,
    required this.count,
    required this.charset,
    required this.updatedAt,
  });

  final String routerProfileId;
  final String prefix;
  final int codeLength;
  final int count;
  final String charset;
  final DateTime updatedAt;

  factory VoucherGenerationSettings.defaults(String routerProfileId) =>
      VoucherGenerationSettings(
        routerProfileId: routerProfileId,
        prefix: 'D',
        codeLength: 6,
        count: 50,
        charset: '0123456789',
        updatedAt: DateTime.now(),
      );

  void validate() {
    if (routerProfileId.trim().isEmpty) {
      throw const FormatException('A router profile is required.');
    }
    if (prefix.runes.length > 32 ||
        prefix.runes.any((rune) => rune <= 32 || rune == 127)) {
      throw const FormatException('The prefix must be at most 32 visible characters.');
    }
    if (codeLength < 1 || codeLength > 32) {
      throw const FormatException('Code length must be between 1 and 32.');
    }
    if (count < 1 || count > 5000) {
      throw const FormatException('Batch size must be between 1 and 5000.');
    }
    final characters = charset.runes.toList(growable: false);
    if (characters.length < 2 ||
        characters.length > 128 ||
        characters.toSet().length != characters.length ||
        characters.any((rune) => rune <= 32 || rune == 127)) {
      throw const FormatException(
        'Use 2 to 128 unique visible characters for the character set.',
      );
    }
  }

  Map<String, Object?> toDatabaseMap() => {
        'router_profile_id': routerProfileId,
        'prefix': prefix,
        'code_length': codeLength,
        'count': count,
        'charset': charset,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory VoucherGenerationSettings.fromDatabaseMap(
    Map<String, Object?> row,
  ) =>
      VoucherGenerationSettings(
        routerProfileId: row['router_profile_id']! as String,
        prefix: row['prefix']! as String,
        codeLength: row['code_length']! as int,
        count: row['count']! as int,
        charset: row['charset']! as String,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          row['updated_at']! as int,
        ),
      );
}
