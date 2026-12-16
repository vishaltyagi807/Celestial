import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/features/history/application/response_library.controller.dart';
import 'package:celestial/features/history/domain/stored_response.dart';
import 'package:celestial/features/http/domain/http_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final historyPaneOpenProvider = NotifierProvider<HistoryPaneOpen, bool>(
  HistoryPaneOpen.new,
);

class HistoryPaneOpen extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void close() => state = false;
}

enum ResponseSource { live, history, saved }

String formatStamp(DateTime time) {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final clock = '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(time.year, time.month, time.day);
  final difference = today.difference(day).inDays;
  if (difference == 0) return clock;
  if (difference == 1) return 'Yesterday $clock';
  return '${time.year}-${two(time.month)}-${two(time.day)} $clock';
}

String _formatDuration(Duration duration) {
  final ms = duration.inMicroseconds / 1000;
  if (ms < 1000) return '${ms.round()} ms';
  return '${(ms / 1000).toStringAsFixed(2)} s';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

Color statusColor(BuildContext context, int code) {
  final palette = context.palette;
  return switch (code) {
    >= 200 && < 300 => palette.success,
    >= 300 && < 400 => palette.secondary,
    >= 400 && < 500 => palette.warning,
    _ => palette.danger,
  };
}

Future<void> saveResponseFlow(
  BuildContext context,
  WidgetRef ref,
  String path,
  HttpResult result,
) async {
  final name = await showTextPrompt(
    context,
    title: 'Save response',
    label: 'Name',
    initial: '${result.statusCode} ${result.reasonPhrase}'.trim(),
    confirmLabel: 'Save',
    icon: Icons.bookmark_add_outlined,
  );
  if (name == null || !context.mounted) return;
  try {
    final entry = await ref
        .read(responseLibraryProvider.notifier)
        .save(path, result, name);
    if (context.mounted) showToast(context, 'Saved response “${entry.name}”');
  } catch (error) {
    if (context.mounted) {
      showToast(context, 'Could not save response: $error', error: true);
    }
  }
}

class ResponseLibraryBar extends ConsumerWidget {
  const ResponseLibraryBar({
    super.key,
    required this.path,
    required this.library,
    required this.result,
    required this.source,
    this.entry,
  });

  final String path;
  final ResponseLibrary library;
  final HttpResult? result;
  final ResponseSource source;
  final StoredResponse? entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final open = ref.watch(historyPaneOpenProvider);
    final count = library.history.length + library.saved.length;
    final (color, label) = switch (source) {
      ResponseSource.live => (palette.success, 'LIVE'),
      ResponseSource.history => (palette.secondary, 'HISTORY'),
      ResponseSource.saved => (palette.primary, 'SAVED'),
    };
    final detail = switch (source) {
      ResponseSource.live =>
        result == null ? 'No response yet' : formatStamp(result!.sentAt),
      ResponseSource.history => formatStamp(
        entry?.result.sentAt ?? DateTime.now(),
      ),
      ResponseSource.saved => entry?.name ?? '',
    };

    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.04),
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          GlowDot(color: color, size: 6),
          const SizedBox(width: 8),
          Text(label, style: AppTheme.label(palette, color: color, size: 9.5)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.mono(size: 11.5, color: palette.textMuted),
            ),
          ),
          if (source != ResponseSource.live && library.viewing != null)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: HudChip(
                label: 'Latest',
                icon: Icons.fast_forward_outlined,
                onTap: () =>
                    ref.read(responseLibraryProvider.notifier).showLive(path),
              ),
            ),
          if (result != null && source != ResponseSource.saved)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: HudChip(
                label: 'Save',
                icon: Icons.bookmark_add_outlined,
                onTap: () => saveResponseFlow(context, ref, path, result!),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: HudChip(
              label: count == 0 ? 'History' : 'History · $count',
              icon: Icons.history,
              selected: open,
              onTap: () => ref.read(historyPaneOpenProvider.notifier).toggle(),
            ),
          ),
        ],
      ),
    );
  }
}

class ResponseHistoryPane extends ConsumerWidget {
  const ResponseHistoryPane({
    super.key,
    required this.path,
    required this.library,
    required this.selectedId,
  });

  final String path;
  final ResponseLibrary library;
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final controller = ref.read(responseLibraryProvider.notifier);

    Future<void> rename(StoredResponse entry) async {
      final name = await showTextPrompt(
        context,
        title: 'Rename saved response',
        label: 'Name',
        initial: entry.name,
        confirmLabel: 'Rename',
      );
      if (name != null) await controller.rename(path, entry, name);
    }

    Future<void> delete(StoredResponse entry, {required bool saved}) async {
      if (saved) {
        final confirmed = await showConfirm(
          context,
          title: 'Delete saved response',
          message: 'Delete “${entry.name}”? This cannot be undone.',
          confirmLabel: 'Delete',
          danger: true,
        );
        if (!confirmed) return;
      }
      await controller.delete(path, entry);
    }

    Future<void> clear() async {
      final confirmed = await showConfirm(
        context,
        title: 'Clear history',
        message:
            'Remove all ${library.history.length} history entries for this request? Saved responses are kept.',
        confirmLabel: 'Clear',
        danger: true,
      );
      if (confirmed) await controller.clearHistory(path);
    }

    Widget header(String title, int count, {Widget? action}) => Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 4),
      child: Row(
        children: [
          Text(
            title,
            style: AppTheme.label(palette, color: palette.textMuted, size: 9.5),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: AppTheme.mono(size: 10.5, color: palette.primary),
          ),
          const Spacer(),
          ?action,
        ],
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.35),
        border: Border(left: BorderSide(color: palette.border)),
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 10),
        children: [
          header('SAVED', library.saved.length),
          if (library.saved.isEmpty)
            _Hint('Use Save to keep a response with this request.'),
          for (final entry in library.saved)
            _EntryTile(
              entry: entry,
              title: entry.name,
              selected: entry.id == selectedId,
              saved: true,
              onTap: () => controller.view(path, entry),
              actions: [
                HudIconButton(
                  icon: Icons.edit_outlined,
                  size: 13,
                  dimension: 22,
                  tooltip: 'Rename',
                  onPressed: () => rename(entry),
                ),
                HudIconButton(
                  icon: Icons.delete_outline,
                  size: 13,
                  dimension: 22,
                  tooltip: 'Delete',
                  color: palette.danger,
                  onPressed: () => delete(entry, saved: true),
                ),
              ],
            ),
          header(
            'HISTORY',
            library.history.length,
            action: library.history.isEmpty
                ? null
                : HudIconButton(
                    icon: Icons.delete_sweep_outlined,
                    size: 14,
                    dimension: 22,
                    tooltip: 'Clear history',
                    onPressed: clear,
                  ),
          ),
          if (library.history.isEmpty)
            _Hint('Every response you receive is recorded here.'),
          for (final entry in library.history)
            _EntryTile(
              entry: entry,
              title: formatStamp(entry.result.sentAt),
              selected: entry.id == selectedId,
              saved: false,
              onTap: () => controller.view(path, entry),
              actions: [
                HudIconButton(
                  icon: Icons.bookmark_add_outlined,
                  size: 13,
                  dimension: 22,
                  tooltip: 'Save response',
                  onPressed: () =>
                      saveResponseFlow(context, ref, path, entry.result),
                ),
                HudIconButton(
                  icon: Icons.close,
                  size: 13,
                  dimension: 22,
                  tooltip: 'Remove from history',
                  onPressed: () => delete(entry, saved: false),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
    child: Text(
      text,
      style: TextStyle(color: context.palette.textMuted, fontSize: 11.5),
    ),
  );
}

class _EntryTile extends StatefulWidget {
  const _EntryTile({
    required this.entry,
    required this.title,
    required this.selected,
    required this.saved,
    required this.onTap,
    required this.actions,
  });

  final StoredResponse entry;
  final String title;
  final bool selected;
  final bool saved;
  final VoidCallback onTap;
  final List<Widget> actions;

  @override
  State<_EntryTile> createState() => _EntryTileState();
}

class _EntryTileState extends State<_EntryTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final result = widget.entry.result;
    final color = statusColor(context, result.statusCode);
    final accent = widget.selected ? palette.primary : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          decoration: BoxDecoration(
            color: widget.selected
                ? palette.primary.withValues(alpha: 0.1)
                : _hover
                ? palette.primary.withValues(alpha: 0.04)
                : null,
            border: Border(left: BorderSide(color: accent, width: 2)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                padding: const EdgeInsets.symmetric(vertical: 2),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  border: Border.all(color: color.withValues(alpha: 0.5)),
                ),
                child: Text(
                  '${result.statusCode}',
                  style: AppTheme.mono(
                    size: 11,
                    color: color,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (widget.saved) ...[
                          Icon(
                            Icons.bookmark,
                            size: 11,
                            color: palette.primary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.text,
                              fontSize: 12.5,
                              fontWeight: widget.selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${result.requestMethod} · ${_formatDuration(result.duration)} · ${_formatBytes(result.size)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.mono(
                        size: 10.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (_hover || widget.selected) ...widget.actions,
            ],
          ),
        ),
      ),
    );
  }
}
