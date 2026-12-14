import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

import 'app_text_styles.dart';
import 'color_constant.dart';
import 'design_metrics.dart';

class CommonAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final bool showBackButton;
  final VoidCallback? onBack;

  // Optional Action
  final IconData? actionIcon;
  final VoidCallback? onActionTap;

  const CommonAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.showBackButton = true,
    this.onBack,
    this.actionIcon,
    this.onActionTap,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(subtitle != null ? 64 : kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return PreferredSize(
      preferredSize: preferredSize,
      child: ColoredBox(
        color: colorSurface,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DesignMetrics.pageGutter,
          ),
          child: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            centerTitle: true,
            toolbarHeight: preferredSize.height,

            // Leading
            leadingWidth: 32,
            leading: showBackButton
                ? Center(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(
                          DesignMetrics.fieldRadius,
                        ),
                        onTap: onBack ?? () => Navigator.pop(context),
                        child: Container(
                          decoration: BoxDecoration(
                            color: colorSurface,
                            borderRadius: BorderRadius.circular(
                              DesignMetrics.fieldRadius,
                            ),
                            border: Border.all(
                              color: colorAppBarButtonBorder,
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 16,
                            color: colorregulartext,
                          ),
                        ),
                      ),
                    ),
                  )
                : null,

            // Title
            title: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppLocalizedText(
                  title.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bold,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  AppLocalizedText(
                    subtitle!.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.regular,
                  ),
                ],
              ],
            ),

            // Optional Action
            actions: actionIcon != null
                ? [
                    Center(
                      child: SizedBox(
                        width: 32,
                        height: 32,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            DesignMetrics.fieldRadius,
                          ),
                          onTap: onActionTap,
                          child: Container(
                            decoration: BoxDecoration(
                              color: colorSurface,
                              borderRadius: BorderRadius.circular(
                                DesignMetrics.fieldRadius,
                              ),
                              border: Border.all(
                                color: colorAppBarButtonBorder,
                                width: 1,
                              ),
                            ),
                            child: Icon(
                              actionIcon,
                              size: 18,
                              color: colorregulartext,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]
                : null,
          ),
        ),
      ),
    );
  }
}
