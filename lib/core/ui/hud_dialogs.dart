import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_frame.dart';
import 'package:flutter/material.dart';

class HudDialog extends StatelessWidget {
  const HudDialog({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.actions = const [],
    this.width = 440,
    this.onClose,
  });

  final String title;
  final IconData? icon;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: HudFrame(
          cut: 16,
          glow: true,
          color: p.surface,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: p.primary),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(
                        title.toUpperCase(),
                        style: AppTheme.label(p, color: p.primary, size: 12),
                      ),
                    ),
                    if (onClose != null)
                      HudIconButton(
                        icon: Icons.close,
                        tooltip: 'Close',
                        onPressed: onClose,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: child,
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 10,
                      runSpacing: 8,
                      children: actions,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  String? label,
  String initial = '',
  String confirmLabel = 'Create',
  String? hint,
  IconData icon = Icons.edit_outlined,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextPromptDialog(
      title: title,
      label: label,
      initial: initial,
      confirmLabel: confirmLabel,
      hint: hint,
      icon: icon,
    ),
  );
}

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.confirmLabel,
    required this.hint,
    required this.icon,
  });

  final String title;
  final String? label;
  final String initial;
  final String confirmLabel;
  final String? hint;
  final IconData icon;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initial.length,
        );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return HudDialog(
      title: widget.title,
      icon: widget.icon,
      actions: [
        NeonButton(
          label: 'Cancel',
          outlined: true,
          color: p.textMuted,
          onPressed: () => Navigator.of(context).pop(),
        ),
        NeonButton(label: widget.confirmLabel, onPressed: _submit),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.label != null) ...[
            Text(
              widget.label!.toUpperCase(),
              style: AppTheme.label(p, color: p.textMuted, size: 10),
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            style: TextStyle(color: p.text, fontSize: 14),
            decoration: InputDecoration(hintText: widget.hint),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
  }
}

Future<bool> showConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final p = dialogContext.palette;
      return HudDialog(
        title: title,
        icon: danger ? Icons.warning_amber_rounded : Icons.help_outline,
        actions: [
          NeonButton(
            label: 'Cancel',
            outlined: true,
            color: p.textMuted,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
          NeonButton(
            label: confirmLabel,
            color: danger ? p.danger : null,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
        child: Text(message, style: TextStyle(color: p.text, fontSize: 13.5)),
      );
    },
  );
  return result ?? false;
}

enum UnsavedChoice { save, discard, cancel }

Future<UnsavedChoice> showUnsavedDialog(
  BuildContext context,
  String name,
) async {
  final result = await showDialog<UnsavedChoice>(
    context: context,
    builder: (dialogContext) {
      final p = dialogContext.palette;
      return HudDialog(
        title: 'Unsaved changes',
        icon: Icons.save_outlined,
        actions: [
          NeonButton(
            label: 'Cancel',
            outlined: true,
            color: p.textMuted,
            onPressed: () =>
                Navigator.of(dialogContext).pop(UnsavedChoice.cancel),
          ),
          NeonButton(
            label: 'Discard',
            outlined: true,
            color: p.danger,
            onPressed: () =>
                Navigator.of(dialogContext).pop(UnsavedChoice.discard),
          ),
          NeonButton(
            label: 'Save',
            onPressed: () =>
                Navigator.of(dialogContext).pop(UnsavedChoice.save),
          ),
        ],
        child: Text(
          '"$name" has unsaved changes. Save them before closing?',
          style: TextStyle(color: p.text, fontSize: 13.5),
        ),
      );
    },
  );
  return result ?? UnsavedChoice.cancel;
}

void showToast(BuildContext context, String message, {bool error = false}) {
  final p = context.palette;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        width: 460,
        duration: Duration(seconds: error ? 5 : 2),
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              size: 16,
              color: error ? p.danger : p.success,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.text, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
}
