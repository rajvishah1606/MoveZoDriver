import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/constants/common_images.dart';
import '../models/splash_model.dart';

class SplashProvider extends ChangeNotifier {
  int _currentPage = 0;
  final PageController pageController = PageController();

  Timer? _timer;

  SplashProvider() {
    _startAutoSlide();
  }

  int get currentPage => _currentPage;

  final List<SplashModel> onboardingPages = [
    SplashModel(
      logoPath: CommonImages.movezoPartner,
      titleKey: "",
      subtitleKey: "",
      imagePath: CommonImages.ss3,
      buttonTextKey: "next",
    ),
    SplashModel(
      titleKey: "ob_title_2",
      subtitleKey: "ob_subtitle_2",
      imagePath: CommonImages.ss1,
      buttonTextKey: "next",
      highlightWordIndex: 0,
    ),
    SplashModel(
      titleKey: "ob_title_3",
      subtitleKey: "ob_subtitle_3",
      imagePath: CommonImages.ss2,
      buttonTextKey: "get_started",
      highlightWordIndex: 2,
      subtitleHighlightWordIndex: 4,
    ),
  ];

  void updatePage(int index) {
    _currentPage = index;
    notifyListeners();
  }

  void _startAutoSlide() {
    _timer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!pageController.hasClients) return;

      if (_currentPage < onboardingPages.length - 1) {
        pageController.nextPage(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      } else {
        // Stop auto sliding on last page
        _timer?.cancel();
      }
    });
  }

  void nextPage(BuildContext context, VoidCallback onFinished) {
    if (_currentPage < onboardingPages.length - 1) {
      pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _timer?.cancel();
      onFinished();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    pageController.dispose();
    super.dispose();
  }
}
