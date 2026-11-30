import '../models/trip_offer_data.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../widgets/loading_checklist_tile.dart';
import '../widgets/trip_components.dart';
import '../widgets/trip_swipe_button.dart';
import 'receiver_verification_screen.dart';

/// DA-21 step 2: at the drop, when the customer booked Loading Help, the
/// mirror of the Loading Checklist. Every item must be ticked before the
/// receiver is verified.
class UnloadChecklistScreen extends StatefulWidget {
  const UnloadChecklistScreen({
    super.key,
    required this.tripId,
    required this.offerData,
  });

  final String tripId;
  final Map<String, dynamic> offerData;

  @override
  State<UnloadChecklistScreen> createState() => _UnloadChecklistScreenState();
}

class _UnloadChecklistScreenState extends State<UnloadChecklistScreen> {
  bool _itemsUnloaded = false;
  bool _fragileItemsUnloaded = false;
  String? _validationMessage;

  void _continue() {
    if (!_itemsUnloaded || !_fragileItemsUnloaded) {
      setState(
        () => _validationMessage = 'Complete every unload checklist item.',
      );
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ReceiverVerificationScreen(
          tripId: widget.tripId,
          offerData: widget.offerData,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TripFlowLock(
    tripId: widget.tripId,
    loadId: TripOfferData(widget.offerData).loadId,
    child: Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 18),
          children: [
            const TripPageHeader(
              showBack: false,
              title: 'Unload Checklist',
              subtitle: 'Shipment in Progress',
            ),
            const SizedBox(height: 12),
            AppLocalizedText(
              'Unload Checklist',
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            const SizedBox(height: 8),
            LoadingChecklistTile(
              value: _itemsUnloaded,
              onChanged: (value) => setState(() {
                _itemsUnloaded = value;
                _validationMessage = null;
              }),
              title: 'Items Unloaded',
              subtitle: TripOfferData(widget.offerData).isTwoWheelerJob
                  ? 'checklist_handed_over'.tr()
                  : TripOfferData(widget.offerData).isTruckJob
                  ? 'delivery_unload_items_sub'.tr()
                  : 'checklist_unloaded_vehicle'.tr(),
            ),
            LoadingChecklistTile(
              value: _fragileItemsUnloaded,
              onChanged: (value) => setState(() {
                _fragileItemsUnloaded = value;
                _validationMessage = null;
              }),
              title: 'Fragile items securely unloaded',
              subtitle: TripOfferData(widget.offerData).isTwoWheelerJob
                  ? 'checklist_handed_undamaged'.tr()
                  : 'Proper strapping applied',
            ),
            if (_validationMessage != null) ...[
              const SizedBox(height: 10),
              AppLocalizedText(
                _validationMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: error,
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 10, 25, 18),
          child: TripSwipeButton(
            key: const ValueKey('unload-checklist-continue'),
            label: 'Continue',
            onPressed: () async => _continue(),
          ),
        ),
      ),
    ),
  );
}
