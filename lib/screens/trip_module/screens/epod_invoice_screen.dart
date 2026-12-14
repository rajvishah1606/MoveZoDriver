import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_pages.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';
import '../widgets/trip_components.dart';
import 'epod_pdf.dart';
import 'rate_trip_screen.dart';
import 'support_dispute_screen.dart';

class EpodInvoiceScreen extends StatefulWidget {
  const EpodInvoiceScreen({
    super.key,
    required this.tripId,
    required this.offerData,
    this.proofPath,
  });

  final String tripId;
  final Map<String, dynamic> offerData;
  final String? proofPath;

  @override
  State<EpodInvoiceScreen> createState() => _EpodInvoiceScreenState();
}

class _EpodInvoiceScreenState extends State<EpodInvoiceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TripProvider>().loadEpodSummary(widget.tripId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final offer = TripOfferData({
      ...widget.offerData,
      ...provider.completionResult,
      ...provider.epodResult,
    });
    return Scaffold(
      backgroundColor: colorbackground,
      bottomNavigationBar: TripBottomBar(
        children: [
          TripPrimaryButton(
            label: 'Rate Now',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RateTripScreen(
                  tripId: widget.tripId,
                  offerData: widget.offerData,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 4, 25, 22),
          children: [
            TripPageHeader(
              title: "epod_invoice_title".tr(),
              subtitle: 'epod_invoice_subtitle'.tr(),
              onBack: () =>
                  Navigator.popUntil(context, (route) => route.isFirst),
            ),
            const SizedBox(height: 10),
            const _CompletionBanner(),
            const SizedBox(height: 18),
            AppLocalizedText(
              'Delivery Summary',
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            const SizedBox(height: 10),
            // if (provider.isLoading)
            //   const Padding(
            //     padding: EdgeInsets.only(bottom: 10),
            //     child: LinearProgressIndicator(),
            //   ),
            // if (provider.errorMessage != null)
            //   Padding(
            //     padding: const EdgeInsets.only(bottom: 10),
            //     child: Row(
            //       children: [
            //         Expanded(child: Text(provider.errorMessage!)),
            //         TextButton(
            //           onPressed: () => provider.loadEpodSummary(widget.tripId),
            //           child: const Text('Retry'),
            //         ),
            //       ],
            //     ),
            //   ),
            _DeliverySummaryCard(offer: offer, proofPath: widget.proofPath),
            const SizedBox(height: 14),
            _InvoiceCard(offer: offer),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  // Builder: the share sheet points from this tile.
                  child: Builder(
                    builder: (context) => _SummaryAction(
                      icon: CommonImages.Download,
                      color: themed(0xFF1648FF),
                      title: 'Download Invoice / ePOD',
                      subtitle: 'View or share PDF',
                      onTap: () => showEpodPdfSheet(
                        context,
                        tripId: widget.tripId,
                        reference: offer.orderId,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryAction(
                    icon: CommonImages.Raise_Dispute,
                    color: themed(0xFFFF3F46),
                    title: 'Raise a Dispute',
                    subtitle: 'Need support?',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SupportDisputeScreen(
                          tripId: widget.tripId,
                          offerData: widget.offerData,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pushNamedAndRemoveUntil(
                  context,
                  Routes.driverWallet,
                  (route) => false,
                ),
                child: AppLocalizedText(
                  'Back to Home',
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorsecondary,
                    decoration: TextDecoration.underline,
                    decorationColor: colorsecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletionBanner extends StatelessWidget {
  const _CompletionBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: themed(0xFFEFF1FD),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.check_circle_rounded,
            color: themed(0xFF262AC1),
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'Delivery Completed',
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              AppLocalizedText(
                'Shipment has been successfully delivered.',
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: themed(0xFFE7E8FF),
            borderRadius: BorderRadius.circular(7),
          ),
          child: AppLocalizedText(
            'COMPLETED',
            style: TextStyle(
              color: themed(0xFF262AC1),
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _DeliverySummaryCard extends StatelessWidget {
  const _DeliverySummaryCard({required this.offer, this.proofPath});

  final TripOfferData offer;
  final String? proofPath;

  @override
  Widget build(BuildContext context) {
    final media = offer.mediaUrls.take(4).toList();
    final hasLocalProof = proofPath != null && proofPath!.isNotEmpty;
    final mediaCount = media.length + (hasLocalProof ? 1 : 0);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          if (mediaCount > 0)
            SizedBox(
              height: 82,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: mediaCount,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final local = hasLocalProof && index == 0;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: local
                        ? Image.file(
                            File(proofPath!),
                            width: 82,
                            height: 82,
                            fit: BoxFit.cover,
                          )
                        : Image.network(
                            media[index - (hasLocalProof ? 1 : 0)],
                            width: 82,
                            height: 82,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: themed(0xFFF2F2F2),
                              child: SizedBox(width: 82, height: 82),
                            ),
                          ),
                  );
                },
              ),
            ),
          if (mediaCount > 0) const SizedBox(height: 8),
          _SummaryRow(
            icon: CommonImages.verified,
            title: 'Delivery OTP',
            value: offer.deliveryOtp.isEmpty ? 'Verified' : offer.deliveryOtp,
            badge: 'VERIFIED',
          ),
          _SummaryRow(
            icon: CommonImages.Map_Point,
            title: 'Delivery Location (GPS)',
            value: offer.deliveryLocationLabel,
          ),
          _SummaryRow(
            icon: CommonImages.Clock_Circle,
            title: 'Delivery Time',
            value: offer.deliveryTimeLabel,
          ),
          _SummaryRow(
            icon: CommonImages.FullNamePersonImage,
            title: 'Receiver Details',
            // The job is over: the name, not the number.
            value: offer.receiverName,
          ),
          _SummaryRow(
            icon: CommonImages.pen,
            title: 'Receiver Signature',
            value: proofPath == null && offer.signatureUrl.isEmpty
                ? 'Not submitted'
                : 'Proof submitted',
            trailing: proofPath != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(
                      File(proofPath!),
                      width: 92,
                      height: 36,
                      fit: BoxFit.cover,
                    ),
                  )
                : offer.signatureUrl.isEmpty
                ? null
                : ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.network(
                      offer.signatureUrl,
                      width: 92,
                      height: 36,
                      fit: BoxFit.cover,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.title,
    required this.value,
    this.badge,
    this.trailing,
  });

  final String icon;
  final String title;
  final String value;
  final String? badge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 11),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: themed(0xFFF0F0F0))),
    ),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: themed(0xFFEFF1FD),
            shape: BoxShape.circle,
          ),
          child: Image.asset(
            icon,
            color: colorsecondary,
            height: 18,
            width: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                title,
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
        trailing ?? const SizedBox.shrink(),
        if (badge != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: themed(0xFFE2F8E6),
              borderRadius: BorderRadius.circular(6),
            ),
            child: AppLocalizedText(
              badge!,
              style: TextStyle(
                color: themed(0xFF15931B),
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    ),
  );
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.offer});

  final TripOfferData offer;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Image.asset(
              CommonImages.Document,
              color: themed(0xFF1648FF),
              height: 20,
              width: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppLocalizedText(
                'GST Invoice',
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: themed(0xFFE2F8E6),
                borderRadius: BorderRadius.circular(6),
              ),
              child: AppLocalizedText(
                'E-WAY GENERATED',
                style: TextStyle(
                  color: themed(0xFF15931B),
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const Divider(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    'Invoice No.',
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  AppLocalizedText(
                    offer.invoiceNumber,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 1, height: 38, color: themed(0xFFF0F0F0)),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppLocalizedText(
                  'Total Amount',
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
                AppLocalizedText(
                  '₹${offer.fare}',
                  style: TextStyle(
                    fontSize: Fonts.sizeHeading,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}

class _SummaryAction extends StatelessWidget {
  const _SummaryAction({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final String icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  // Grows with a long (e.g. Hindi) title instead of overflowing.
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Image.asset(
              icon,
              color: Colors.white,
              width: 16,
              height: 16,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                AppLocalizedText(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
