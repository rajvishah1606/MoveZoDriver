class Fonts {
  static const String rootPath = "assets/fonts/";

  static const String fontFamily = "Satoshi";

  /// For the characters Satoshi lacks (Hindi, Gujarati, ₹), in place of the
  /// phone's own fonts. Needed on any style that doesn't inherit the theme's
  /// (a [TextPainter], a button or app-bar text style).
  static const List<String> fallback = [
    'NotoSansDevanagari',
    'NotoSansGujarati',
  ];

  // The one text scale of both MoveZo apps (customer and driver). Use only
  // these sizes; change a value here to change it everywhere.
  /// Badges and timestamps.
  static const double sizeCaption = 10;

  /// Body text, hints and inputs (regular / medium weight).
  static const double sizeRegular = 12;

  /// Emphasised text, card titles and every button label (semi-bold / bold).
  static const double sizeBold = 14;

  /// Popup, sheet and section titles.
  static const double sizeTitle = 16;

  /// Auth page titles, OTP digits and amounts.
  static const double sizeHeading = 20;

  /// The single largest figure or headline of a screen.
  static const double sizeDisplay = 24;

  static const String satoshiRegular = fontFamily;
  static const String satoshiMedium = fontFamily;
  static const String satoshiBold = fontFamily;
  static const String satoshiBlack = fontFamily;

  // Legacy aliases stay available so existing widgets inherit Satoshi without
  // rewriting or removing screen logic.
  // static const String helveticaRegular = fontFamily;
  // static const String helveticaBold = fontFamily;
  // static const String helveticaSemiBold = fontFamily;
}
