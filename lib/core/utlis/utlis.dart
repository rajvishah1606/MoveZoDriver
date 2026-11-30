import 'package:flutter/material.dart';

import '../constants/color_constant.dart';

class Utils {
  static Widget getCircularLoading() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [CircularProgressIndicator(color: colorPrimary)],
    );
  }
}
