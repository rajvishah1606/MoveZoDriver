/// [name] with the first letter of every word in capitals ("jayesh
/// chandnani" → "Jayesh Chandnani"), single-spaced and trimmed.
///
/// Only the first letter of a word changes: the rest stays as written, so
/// "D'Souza", "McDonald" and "RAVI" are left alone. Scripts without capitals
/// (Hindi, Gujarati) are unchanged.
String capitalizeName(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .map((word) => word[0].toUpperCase() + word.substring(1))
    .join(' ');
