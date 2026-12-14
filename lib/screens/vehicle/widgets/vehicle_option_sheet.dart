import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/widgets/app_localized_text.dart';

/// Searchable presentation only: returns the original API value unchanged.
class VehicleOptionSheet extends StatefulWidget {
  const VehicleOptionSheet({
    super.key,
    required this.label,
    required this.values,
    required this.selected,
    required this.displayValue,
  });
  final String label;
  final List<String> values;
  final String selected;
  final String Function(String) displayValue;
  @override
  State<VehicleOptionSheet> createState() => _VehicleOptionSheetState();
}

class _VehicleOptionSheetState extends State<VehicleOptionSheet> {
  final _search = TextEditingController();
  String _query = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  IconData get _icon => switch (widget.label) {
    'fuel_type' => Icons.local_gas_station_outlined,
    'body_type' => Icons.inventory_2_outlined,
    _ => Icons.local_shipping_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final visible = widget.values
        .where(
          (value) => '${widget.displayValue(value)} $value'
              .toLowerCase()
              .contains(_query),
        )
        .toList();
    final available =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).top -
        24;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: available.clamp(220.0, MediaQuery.sizeOf(context).height * .72),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 18),
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: colorborder,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 25),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: primaryGradient,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(_icon, color: Colors.white, size: 25),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeHeading,
                            fontWeight: FontWeight.w700,
                            color: colorregulartext,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'vehicle_picker_hint'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular,
                            color: colorRegularSubText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: colorRegularSubText),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(25, 20, 25, 14),
              child: TextField(
                key: const ValueKey('vehicle-option-search'),
                controller: _search,
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                style: TextStyle(color: colorregulartext),
                decoration: InputDecoration(
                  hintText: 'vehicle_picker_search'.tr(),
                  hintStyle: TextStyle(color: colorRegularSubText),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: colorRegularSubText,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'vehicle_picker_clear'.tr(),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                  filled: true,
                  fillColor: colorbackground,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 16,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: colorAppBarButtonBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: colorsecondary),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 25),
              child: Text(
                'vehicle_picker_count'.tr(args: ['${visible.length}']),
                style: TextStyle(
                  color: colorRegularSubText,
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(25),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.search_off_rounded,
                              size: 38,
                              color: colorRegularSubText,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'vehicle_picker_empty'.tr(),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colorRegularSubText),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(25, 0, 25, 24),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final value = visible[index];
                        final selected = value == widget.selected;
                        return Material(
                          color: selected ? themed(0xFFF0F3FF) : colorSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                              color: selected
                                  ? colorsecondary
                                  : colorAppBarButtonBorder,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Semantics(
                            selected: selected,
                            inMutuallyExclusiveGroup: true,
                            button: true,
                            child: InkWell(
                              key: ValueKey('kyc-dropdown-option-$value'),
                              onTap: () => Navigator.pop(context, value),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? colorsecondary.withValues(
                                                alpha: .12,
                                              )
                                            : colorbackground,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        _icon,
                                        size: 20,
                                        color: selected
                                            ? colorsecondary
                                            : colorRegularSubText,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: AppLocalizedText(
                                        widget.displayValue(value),
                                        style: TextStyle(
                                          fontSize: Fonts.sizeBold,
                                          fontWeight: selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: colorregulartext,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Icon(
                                      selected
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      color: selected
                                          ? colorsecondary
                                          : colorborder,
                                      size: 22,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
