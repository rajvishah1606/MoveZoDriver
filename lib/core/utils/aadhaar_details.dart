import 'dart:convert';
import 'dart:typed_data';

/// The holder's details in a DigiLocker Aadhaar XML:
/// `<Poi name dob gender/>` and `<Poa house street ... pc/>`.
class AadhaarDetails {
  const AadhaarDetails({this.name = '', this.dob, this.address = ''});

  final String name;
  final DateTime? dob;
  final String address;

  factory AadhaarDetails.fromXml(Uint8List bytes) {
    final xml = utf8.decode(bytes, allowMalformed: true);
    String attribute(String tag, String name) =>
        (RegExp('<$tag\\b[^>]*\\b$name="([^"]*)"').firstMatch(xml)?.group(1) ??
                '')
            .replaceAll('&apos;', "'")
            .replaceAll('&quot;', '"')
            .replaceAll('&amp;', '&')
            .trim();

    return AadhaarDetails(
      name: attribute('Poi', 'name'),
      dob: _date(attribute('Poi', 'dob')),
      address: [
        for (final part in const [
          'house',
          'street',
          'lm',
          'loc',
          'vtc',
          'dist',
          'state',
          'pc',
        ])
          attribute('Poa', part),
      ].where((part) => part.isNotEmpty).join(', '),
    );
  }

  /// DD-MM-YYYY, DD/MM/YYYY or YYYY-MM-DD; null for anything else (some
  /// records only carry the birth year).
  static DateTime? _date(String text) {
    final dayFirst = RegExp(
      r'^(\d{2})[-/](\d{2})[-/](\d{4})$',
    ).firstMatch(text);
    if (dayFirst == null) return DateTime.tryParse(text);
    return DateTime(
      int.parse(dayFirst[3]!),
      int.parse(dayFirst[2]!),
      int.parse(dayFirst[1]!),
    );
  }
}
