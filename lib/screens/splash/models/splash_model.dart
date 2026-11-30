class SplashModel {
  final String? logoPath;
  final String titleKey;
  final String subtitleKey;
  final String imagePath;
  final String buttonTextKey;
  final int highlightWordIndex;
  final int subtitleHighlightWordIndex;

  SplashModel({
    this.logoPath,
    required this.titleKey,
    required this.subtitleKey,
    required this.imagePath,
    required this.buttonTextKey,
    this.highlightWordIndex = -1,
    this.subtitleHighlightWordIndex = -1,
  });
}
