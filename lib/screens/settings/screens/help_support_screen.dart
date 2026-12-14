import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../data/help_support_api.dart';
import '../../../core/constants/design_metrics.dart';

/// Help & Support (Profile): the topics from GET /help-and-support; a tap
/// opens one (GET /help-and-support/:id).
class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key, this.api});

  /// For tests.
  final HelpSupportApi? api;

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  late final HelpSupportApi _api = widget.api ?? HelpSupportApi();
  late Future<List<HelpTopic>> _topics = _api.topics();

  Future<void> _reload() async {
    final next = _api.topics();
    setState(() => _topics = next);
    await next.catchError((_) => const <HelpTopic>[]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    appBar: const CommonAppBar(
      title: 'help_support',
      subtitle: 'help_subtitle',
    ),
    body: FutureBuilder<List<HelpTopic>>(
      future: _topics,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final topics = snapshot.data ?? const <HelpTopic>[];
        if (snapshot.hasError || topics.isEmpty) {
          return _Message(
            text: snapshot.hasError ? 'help_load_failed' : 'help_empty',
            onRetry: snapshot.hasError ? _reload : null,
          );
        }
        return RefreshIndicator(
          onRefresh: _reload,
          child: ListView.separated(
            key: const ValueKey('help-topics'),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            itemCount: topics.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final topic = topics[index];
              return Material(
                color: colorSurface,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  key: ValueKey('help-topic-${topic.id}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => HelpTopicScreen(topic: topic, api: _api),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.help_outline_rounded,
                          color: colorsecondary,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (topic.category.isNotEmpty)
                                AppLocalizedText(
                                  topic.category,
                                  translate: false,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular,
                                    fontWeight: FontWeight.w700,
                                    color: colorsecondary,
                                  ),
                                ),
                              AppLocalizedText(
                                topic.title.isEmpty ? topic.body : topic.title,
                                translate: false,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: Fonts.sizeBold,
                                  fontWeight: FontWeight.w600,
                                  color: colorregulartext,
                                ),
                              ),
                              if (topic.title.isNotEmpty &&
                                  topic.body.isNotEmpty)
                                AppLocalizedText(
                                  topic.body,
                                  translate: false,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular,
                                    color: colorRegularSubText,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colorRegularSubText,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    ),
  );
}

/// One Help & Support topic: shown at once from the list, then refreshed
/// from GET /help-and-support/:id.
class HelpTopicScreen extends StatefulWidget {
  const HelpTopicScreen({super.key, required this.topic, required this.api});

  final HelpTopic topic;
  final HelpSupportApi api;

  @override
  State<HelpTopicScreen> createState() => _HelpTopicScreenState();
}

class _HelpTopicScreenState extends State<HelpTopicScreen> {
  late HelpTopic _topic = widget.topic;
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    if (widget.topic.id.isNotEmpty) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final latest = await widget.api.topic(widget.topic.id);
      if (!mounted) return;
      setState(() {
        if (latest == null) {
          _gone = true;
        } else {
          _topic = latest;
        }
      });
    } catch (_) {
      // Keep what the list gave.
    }
  }

  Future<void> _launch(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: AppLocalizedText('help_open_failed'.tr()),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final topic = _topic;
    final whatsapp = topic.whatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(title: 'help_support'),
      body: _gone
          ? const _Message(text: 'help_topic_unavailable')
          : ListView(
              key: const ValueKey('help-topic-detail'),
              padding: const EdgeInsets.fromLTRB(25, 12, 25, 32),
              children: [
                if (topic.title.isNotEmpty)
                  AppLocalizedText(
                    topic.title,
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeTitle,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                const SizedBox(height: 12),
                SelectableText(
                  topic.body,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    height: 1.55,
                    color: colorregulartext,
                  ),
                ),
                if (topic.hasContact) ...[
                  const SizedBox(height: 20),
                  if (topic.phone.isNotEmpty)
                    _ContactButton(
                      key: const ValueKey('help-call'),
                      icon: Icons.call_outlined,
                      label: 'help_call'.tr(args: [topic.phone]),
                      onTap: () =>
                          _launch(Uri(scheme: 'tel', path: topic.phone)),
                    ),
                  if (whatsapp.isNotEmpty)
                    _ContactButton(
                      key: const ValueKey('help-whatsapp'),
                      icon: Icons.chat_outlined,
                      label: 'help_whatsapp'.tr(),
                      onTap: () => _launch(Uri.https('wa.me', '/$whatsapp')),
                    ),
                  if (topic.email.isNotEmpty)
                    _ContactButton(
                      key: const ValueKey('help-email'),
                      icon: Icons.mail_outline_rounded,
                      label: 'help_email'.tr(args: [topic.email]),
                      onTap: () =>
                          _launch(Uri(scheme: 'mailto', path: topic.email)),
                    ),
                ],
              ],
            ),
    );
  }
}

class _ContactButton extends StatelessWidget {
  const _ContactButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(46),
        alignment: Alignment.centerLeft,
        side: BorderSide(color: colorsecondary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
      ),
      icon: Icon(icon, color: colorsecondary),
      label: AppLocalizedText(
        label,
        translate: false,
        style: TextStyle(color: colorregulartext, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.support_agent_rounded, size: 40, color: colorDarkGrey),
          const SizedBox(height: 10),
          AppLocalizedText(
            text.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: Fonts.sizeBold,
              color: colorRegularSubText,
            ),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: AppLocalizedText('retry'.tr()),
            ),
        ],
      ),
    ),
  );
}
