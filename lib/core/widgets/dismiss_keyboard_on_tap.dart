import 'package:flutter/material.dart';

/// Closes the keyboard on a tap anywhere outside the focused text field,
/// for every field below it, including those in sheets and dialogs. Moving
/// from one field to another keeps the keyboard open.
class DismissKeyboardOnTap extends StatelessWidget {
  const DismissKeyboardOnTap({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      EditableTextTapOutsideIntent:
          CallbackAction<EditableTextTapOutsideIntent>(
            onInvoke: (intent) {
              intent.focusNode.unfocus();
              return null;
            },
          ),
    },
    child: child,
  );
}
