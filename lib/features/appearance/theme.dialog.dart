import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:celestial/core/ui/chamfer_border.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/features/appearance/theme.controller.dart';
import 'package:celestial/features/appearance/theme_editor.dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showThemeDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _ThemeDialog(),
  );
}

class _ThemeDialog extends ConsumerWidget {
  const _ThemeDialog();

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    CelestialPalette base, {
    bool asNew = false,
  }) async {
    final initial = asNew
        ? base.copyWith(
            id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
            name: '${base.name} Custom',
            builtIn: false,
          )
        : base;
    final result = await showThemeEditor(context, initial, isNew: asNew);
    if (result != null) ref.read(themeControllerProvider).saveCustom(result);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    CelestialPalette palette,
  ) async {
    final confirmed = await showConfirm(
      context,
      title: 'Delete theme',
      message: 'Delete the custom theme "${palette.name}"?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (confirmed) ref.read(themeControllerProvider).deleteCustom(palette.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final palettes = ref.watch(allPalettesProvider);
    final mode = ref.watch(themeModeProvider);
    final dark = ref.watch(darkPaletteProvider);
    final light = ref.watch(lightPaletteProvider);
    final controller = ref.read(themeControllerProvider);

    Widget grid(Brightness brightness, CelestialPalette selected) {
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final p in palettes.where((p) => p.brightness == brightness))
            _ThemeCard(
              palette: p,
              selected: p.id == selected.id,
              onSelect: () => controller.select(p),
              onDuplicate: () => _edit(context, ref, p, asNew: true),
              onEdit: p.builtIn ? null : () => _edit(context, ref, p),
              onDelete: p.builtIn ? null : () => _delete(context, ref, p),
            ),
        ],
      );
    }

    return HudDialog(
      title: 'Appearance',
      icon: Icons.palette_outlined,
      width: 800,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        NeonButton(
          label: 'Create theme',
          icon: Icons.add,
          outlined: true,
          onPressed: () => _edit(context, ref, palette, asNew: true),
        ),
        NeonButton(label: 'Done', onPressed: () => Navigator.of(context).pop()),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionLabel('Mode'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                HudChip(
                  label: 'System',
                  icon: Icons.brightness_auto_outlined,
                  selected: mode == ThemeMode.system,
                  onTap: () => controller.setMode(ThemeMode.system),
                ),
                HudChip(
                  label: 'Dark',
                  icon: Icons.dark_mode_outlined,
                  selected: mode == ThemeMode.dark,
                  onTap: () => controller.setMode(ThemeMode.dark),
                ),
                HudChip(
                  label: 'Light',
                  icon: Icons.light_mode_outlined,
                  selected: mode == ThemeMode.light,
                  onTap: () => controller.setMode(ThemeMode.light),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const SectionLabel('Dark themes'),
            const SizedBox(height: 8),
            grid(Brightness.dark, dark),
            const SizedBox(height: 20),
            const SectionLabel('Light themes'),
            const SizedBox(height: 8),
            grid(Brightness.light, light),
            const SizedBox(height: 14),
            Text(
              'Hover a theme to duplicate it into a custom theme. Choices are saved and restored on next launch.',
              style: TextStyle(color: palette.textMuted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatefulWidget {
  const _ThemeCard({
    required this.palette,
    required this.selected,
    required this.onSelect,
    required this.onDuplicate,
    this.onEdit,
    this.onDelete,
  });

  final CelestialPalette palette;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onDuplicate;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  State<_ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<_ThemeCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final current = context.palette;
    final p = widget.palette;
    final highlight = widget.selected || _hover;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 172,
          height: 118,
          decoration: ShapeDecoration(
            color: p.background,
            shape: ChamferBorder(
              cut: 10,
              side: BorderSide(
                width: widget.selected ? 1.6 : 1,
                color: widget.selected
                    ? current.primary
                    : highlight
                    ? current.primary.withValues(alpha: 0.5)
                    : current.border,
              ),
            ),
            shadows: [
              BoxShadow(
                color: current.primary.withValues(
                  alpha: widget.selected ? 0.35 : 0,
                ),
                blurRadius: 16,
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(child: _MiniPreview(palette: p)),
              Positioned(
                left: 10,
                right: 10,
                bottom: 8,
                child: Row(
                  children: [
                    if (widget.selected) ...[
                      GlowDot(color: p.primary, size: 6),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        p.name.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    if (!p.builtIn)
                      Text(
                        'CUSTOM',
                        style: AppTheme.mono(size: 9, color: p.secondary),
                      ),
                  ],
                ),
              ),
              if (_hover)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    color: current.surfaceRaised.withValues(alpha: 0.92),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HudIconButton(
                          icon: Icons.copy_all_outlined,
                          size: 13,
                          dimension: 22,
                          tooltip: 'Duplicate as custom',
                          onPressed: widget.onDuplicate,
                        ),
                        if (widget.onEdit != null)
                          HudIconButton(
                            icon: Icons.edit_outlined,
                            size: 13,
                            dimension: 22,
                            tooltip: 'Edit',
                            onPressed: widget.onEdit,
                          ),
                        if (widget.onDelete != null)
                          HudIconButton(
                            icon: Icons.delete_outline,
                            size: 13,
                            dimension: 22,
                            tooltip: 'Delete',
                            color: current.danger,
                            onPressed: widget.onDelete,
                          ),
                      ],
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

class _MiniPreview extends StatelessWidget {
  const _MiniPreview({required this.palette});

  final CelestialPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    Widget bar(Color color, double width) =>
        Container(width: width, height: 4, color: color);

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 30),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 36,
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.border),
            ),
            padding: const EdgeInsets.all(5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(p.success, 14),
                const SizedBox(height: 5),
                bar(p.warning, 18),
                const SizedBox(height: 5),
                bar(p.textMuted, 12),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border.all(color: p.border),
              ),
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: p.background,
                            border: Border.all(color: p.border),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 18,
                        height: 10,
                        decoration: BoxDecoration(
                          color: p.primary,
                          boxShadow: [
                            BoxShadow(
                              color: p.primary.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  bar(p.text.withValues(alpha: 0.7), 50),
                  const SizedBox(height: 4),
                  bar(p.secondary, 34),
                  const SizedBox(height: 4),
                  bar(p.textMuted, 42),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
