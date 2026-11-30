class InputValidators {
  const InputValidators._();

  static String? required(String? value, String message) =>
      value == null || value.trim().isEmpty ? message : null;

  // A practical email check: a dotted local part, an @, a domain of
  // dotted labels, and a letters-only ending of two or more characters.
  static final _email = RegExp(
    r"^[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+(\.[A-Za-z0-9!#$%&'*+/=?^_`{|}~-]+)*"
    r'@[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?'
    r'(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*\.[A-Za-z]{2,}$',
  );

  /// A person's name (NAME_PERSON): letters of any script, with spaces and
  /// `. ' -`, [min] to [max] characters.
  static bool isValidPersonName(String? value, {int min = 2, int max = 30}) {
    final name = (value ?? '').trim();
    return name.length >= min &&
        name.length <= max &&
        RegExp(
          r"^[\p{L}\p{M}][\p{L}\p{M} .'\-]*$",
          unicode: true,
        ).hasMatch(name);
  }

  static const maxEmailLength = 254;

  /// Whether [value] is an email address. An optional email can be empty:
  /// use [optionalEmail] for that.
  static bool isValidEmail(String? value) =>
      value != null &&
      value.trim().length <= maxEmailLength &&
      _email.hasMatch(value.trim());

  /// For an optional email: nothing typed is fine; something typed must be
  /// a valid email, else [invalidMessage].
  static String? optionalEmail(String? value, String invalidMessage) {
    if (value == null || value.trim().isEmpty) return null;
    return isValidEmail(value) ? null : invalidMessage;
  }

  static String? addressLine(String? value, String requiredMessage) {
    final error = required(value, requiredMessage);
    if (error != null) return error;
    return value!.trim().length < 3 ? requiredMessage : null;
  }

  static String? cityOrState(
    String? value,
    String requiredMessage,
    String invalidMessage,
  ) {
    final error = required(value, requiredMessage);
    if (error != null) return error;
    return RegExp(
          r"^[A-Za-z\u0900-\u097F\u0A80-\u0AFF .'-]+$",
        ).hasMatch(value!.trim())
        ? null
        : invalidMessage;
  }

  static String? indianPincode(
    String? value,
    String requiredMessage,
    String invalidMessage,
  ) {
    final error = required(value, requiredMessage);
    if (error != null) return error;
    return RegExp(r'^[1-9][0-9]{5}$').hasMatch(value!.trim())
        ? null
        : invalidMessage;
  }
}
