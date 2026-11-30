enum OtpOrigin {
  login,
  registration;

  bool get requiresKyc => this == OtpOrigin.registration;

  static OtpOrigin from(Object? value) {
    if (value is OtpOrigin) return value;
    return value?.toString() == OtpOrigin.registration.name
        ? OtpOrigin.registration
        : OtpOrigin.login;
  }
}
