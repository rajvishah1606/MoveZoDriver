import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/responsive_body.dart';
import '../models/team_member.dart';
import '../provider/team_provider.dart';
import '../widgets/invite_member_sheet.dart';

class TeamMembersScreen extends StatefulWidget {
  const TeamMembersScreen({super.key});

  @override
  State<TeamMembersScreen> createState() => _TeamMembersScreenState();
}

class _TeamMembersScreenState extends State<TeamMembersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<TeamProvider>().load(),
    );
  }

  void _toast(String message, {bool success = true}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: success
              ? Colors.green.shade700
              : Colors.red.shade700,
        ),
      );
  }

  Future<void> _invite() async {
    final provider = context.read<TeamProvider>();
    final invite = await showInviteMemberSheet(context);
    if (invite == null || !mounted) return;
    final ok = await provider.invite(
      name: invite.name,
      phone: invite.phone,
      role: invite.role,
    );
    if (!mounted) return;
    _toast(
      ok ? 'member_invited'.tr() : (provider.error ?? 'network_error').tr(),
      success: ok,
    );
  }

  Future<void> _remove(TeamMember member) async {
    final provider = context.read<TeamProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: AppLocalizedText('remove_member'.tr()),
        content: AppLocalizedText('remove_member_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: AppLocalizedText('cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              ),
            ),
            child: AppLocalizedText('remove'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await provider.remove(member.id);
    if (!mounted) return;
    _toast(
      ok ? 'member_removed'.tr() : (provider.error ?? 'network_error').tr(),
      success: ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TeamProvider>();
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'team_members',
        subtitle: 'team_subtitle',
      ),
      body: ResponsiveBody(
        child: RefreshIndicator(
          onRefresh: provider.load,
          child: provider.isLoading && provider.members.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(25, 20, 25, 96),
                  children: [
                    if (provider.members.isEmpty)
                      _EmptyState(
                        message: (provider.error ?? 'no_team_members').tr(),
                      )
                    else
                      for (final member in provider.members)
                        _MemberCard(
                          member: member,
                          onRemove: () => _remove(member),
                        ),
                  ],
                ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: provider.isSaving ? null : _invite,
        backgroundColor: colorsecondary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: AppLocalizedText('invite_member'.tr()),
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member, required this.onRemove});

  final TeamMember member;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final active = member.status == TeamMemberStatus.active;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: themed(0xFFE7E7E7)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: iconSurface,
            child: AppLocalizedText(
              member.initials,
              translate: false,
              style: TextStyle(
                fontFamily: Fonts.satoshiBold,
                fontWeight: FontWeight.w700,
                color: colorsecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  member.name,
                  translate: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  '+91 ${member.phone} • ${'role_${member.role.name}'.tr()}',
                  translate: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (active ? Colors.green : Colors.orange).withValues(
                      alpha: 0.14,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: AppLocalizedText(
                    'member_status_${member.status.name}'.tr(),
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: 10,
                      color: active
                          ? Colors.green.shade700
                          : Colors.orange.shade800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onRemove,
            tooltip: 'remove'.tr(),
            icon: const Icon(Icons.person_remove_outlined, size: 20),
            color: Colors.red.shade600,
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 64),
    child: Column(
      children: [
        Image.asset(CommonImages.members, width: 48, height: 48),
        const SizedBox(height: 12),
        AppLocalizedText(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: Fonts.satoshiRegular,
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
      ],
    ),
  );
}
