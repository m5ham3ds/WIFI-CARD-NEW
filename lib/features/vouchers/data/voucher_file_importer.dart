import 'dart:convert';

import 'package:csv/csv.dart';

class ParsedVoucherRow {
  const ParsedVoucherRow({
    required this.lineNumber,
    this.code,
  });

  final int lineNumber;
  final String? code;

  bool get isValid => code != null && code!.isNotEmpty;
}

class ParsedVoucherFile {
  const ParsedVoucherFile({
    required this.rows,
    required this.sourceExtension,
  });

  final List<ParsedVoucherRow> rows;
  final String sourceExtension;
}

/// Parses only data the user explicitly selects for their issued-card stock.
/// It does not submit, probe, or verify any code against a network service.
abstract final class VoucherFileImporter {
  static const int maxFileBytes = 5 * 1024 * 1024;
  static const int maxRows = 5000;
  static const int maxCodeLength = 256;

  static const Set<String> _codeHeaders = {
    'code',
    'voucher',
    'voucher_code',
    'card_code',
    'card',
    'pin',
  };

  static ParsedVoucherFile parse({
    required List<int> bytes,
    required String fileName,
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('The selected file is empty.');
    }
    if (bytes.length > maxFileBytes) {
      throw const FormatException('The selected file is larger than 5 MB.');
    }

    final extension = fileName.split('.').last.toLowerCase();
    if (extension != 'csv' && extension != 'txt') {
      throw const FormatException('Choose a CSV or TXT file.');
    }

    var text = utf8.decode(bytes, allowMalformed: false);
    if (text.startsWith('﻿')) {
      text = text.substring(1);
    }

    final rows = extension == 'txt'
        ? _parseTextLines(text)
        : _parseCsv(text);

    if (rows.isEmpty) {
      throw const FormatException('No voucher rows were found in the file.');
    }
    if (rows.length > maxRows) {
      throw const FormatException('The file contains more than 5000 rows.');
    }

    return ParsedVoucherFile(
      rows: List.unmodifiable(rows),
      sourceExtension: extension,
    );
  }

  static List<ParsedVoucherRow> _parseTextLines(String text) {
    final lines = text.split(RegExp(r'\r\n?|\n'));

    final result = <ParsedVoucherRow>[];

    for (var index = 0; index < lines.length; index++) {
      final code = lines[index].trim();
      if (code.isEmpty) continue;

      result.add(
        ParsedVoucherRow(
          lineNumber: index + 1,
          code: code.length <= maxCodeLength ? code : null,
        ),
      );
    }
    return result;
  }

  static List<ParsedVoucherRow> _parseCsv(String text) {
    final decodedRows = Csv().decode(text);
    if (decodedRows.isEmpty) return const [];

    var codeColumn = 0;
    var firstDataRow = 0;

    final header = decodedRows.first
        .map((value) => value.toString().trim().toLowerCase())
        .toList(growable: false);
    final matchingHeader = header.indexWhere(
      (value) => _codeHeaders.contains(
        value.replaceAll(RegExp(r'[\s-]+'), '_'),
      ),
    );

    if (matchingHeader >= 0) {
      codeColumn = matchingHeader;
      firstDataRow = 1;
    }

    final result = <ParsedVoucherRow>[];
    for (var rowIndex = firstDataRow;
        rowIndex < decodedRows.length;
        rowIndex++) {
      final row = decodedRows[rowIndex];
      if (row.every((value) => value.toString().trim().isEmpty)) {
        continue;
      }

      final rawCode = codeColumn < row.length
          ? row[codeColumn].toString().trim()
          : '';
      result.add(
        ParsedVoucherRow(
          lineNumber: rowIndex + 1,
          code: rawCode.isNotEmpty && rawCode.length <= maxCodeLength
              ? rawCode
              : null,
        ),
      );
    }
    return result;
  }
}
