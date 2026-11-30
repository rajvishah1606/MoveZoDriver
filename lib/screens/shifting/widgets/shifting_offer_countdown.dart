import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/widgets/app_localized_text.dart';
import 'package:movezodriver/core/constants/common_font.dart';
part 'shifting_offer_countdown_state.dart';

class ShiftingOfferCountdown extends StatefulWidget {
  const ShiftingOfferCountdown({super.key, required this.expiresAt});
  final DateTime? expiresAt;
  @override
  State<ShiftingOfferCountdown> createState() => _ShiftingOfferCountdownState();
}
