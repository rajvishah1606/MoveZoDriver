part of '../screens/trip_chat_screen.dart';

class _TripChatComposerState extends State<TripChatComposer> {
  final controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Rebuild so the send button enables/disables with the text.
    controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _send(TripChatProvider chat) async {
    final text = controller.text;
    // Gone from the box as soon as it is sent; it comes back only if the
    // send fails, so nothing is lost.
    controller.clear();
    final sent = await chat.send(text);
    if (!sent && mounted && controller.text.isEmpty) {
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<TripChatProvider>();
    final enabled = !chat.closed;
    final canSend =
        enabled && !chat.sending && controller.text.trim().isNotEmpty;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: color),
    );
    return Container(
      decoration: BoxDecoration(
        color: colorSurface,
        border: Border(top: BorderSide(color: themed(0xFFE6E7EB))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 10, 25, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiMedium,
                    fontSize: Fonts.sizeBold,
                    color: colorregulartext,
                  ),
                  decoration: InputDecoration(
                    hintText: chat.closed
                        ? 'chat_closed_hint'.tr()
                        : localizeUiText('Message', context),
                    hintStyle: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      fontSize: Fonts.sizeBold,
                      color: colorRegularSubText,
                    ),
                    isDense: true,
                    filled: true,
                    fillColor: themed(0xFFF5F6F8),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: border(Colors.transparent),
                    enabledBorder: border(Colors.transparent),
                    disabledBorder: border(Colors.transparent),
                    focusedBorder: border(colorsecondary),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextFieldTapRegion(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: FilledButton(
                    onPressed: canSend ? () => _send(chat) : null,
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: colorsecondary,
                      disabledBackgroundColor: themed(0xFFDADCE3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          DesignMetrics.buttonRadius,
                        ),
                      ),
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
