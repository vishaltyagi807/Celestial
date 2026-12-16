import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/features/appearance/color_picker.dart';
import 'package:flutter/material.dart';

Future<CelestialPalette?> showThemeEditor(
  BuildContext context,
  CelestialPalette initial, {
  bool isNew = false,
}) {
  return showDialog<CelestialPalette>(
    context: context,
    builder: (_) => _ThemeEditorDialog(initial: initial, isNew: isNew),
  );
}

class _ThemeEditorDialog extends StatefulWidget {
  const _ThemeEditorDialog({required this.initial, required this.isNew});

  final CelestialPalette initial;
  final bool isNew;

  @override
  State<_ThemeEditorDialog> createState() => _ThemeEditorDialogState();
}

class _ThemeEditorDialogState extends State<_ThemeEditorDialog> {
  late CelestialPalette _draft = widget.initial;
  late final TextEditingController _name = TextEditingController(
    text: widget.initial.name,
  );
  PaletteRole _role = PaletteRole.primary;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    Navigator.of(context).pop(
      _draft.copyWith(
        name: name.isEmpty ? 'Custom theme' : name,
        builtIn: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return HudDialog(
      title: widget.isNew ? 'Create theme' : 'Edit theme',
      icon: Icons.brush_outlined,
      width: 860,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        NeonButton(
          label: 'Cancel',
          outlined: true,
          color: palette.textMuted,
          onPressed: () => Navigator.of(context).pop(),
        ),
        NeonButton(label: 'Save & apply', icon: Icons.check, onPressed: _save),
      ],
      child: SizedBox(
        height: 470,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 290,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    style: TextStyle(color: palette.text, fontSize: 13.5),
                    decoration: const InputDecoration(hintText: 'Theme name'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      HudChip(
                        label: 'Dark',
                        icon: Icons.dark_mode_outlined,
                        selected: _draft.isDark,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(
                            brightness: Brightness.dark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      HudChip(
                        label: 'Light',
                        icon: Icons.light_mode_outlined,
                        selected: !_draft.isDark,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(
                            brightness: Brightness.light,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const SectionLabel('Colors'),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final role in PaletteRole.values)
                          _RoleTile(
                            role: role,
                            color: _draft.colorOf(role),
                            selected: role == _role,
                            onTap: () => setState(() => _role = role),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionLabel(_role.label),
                  const SizedBox(height: 6),
                  HsvColorPicker(
                    color: _draft.colorOf(_role),
                    onChanged: (color) =>
                        setState(() => _draft = _draft.withColor(_role, color)),
                  ),
                  const SizedBox(height: 16),
                  const SectionLabel('Preview'),
                  const SizedBox(height: 6),
                  Expanded(child: _Preview(palette: _draft)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.role,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final PaletteRole role;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? palette.primary.withValues(alpha: 0.10) : null,
            border: Border(
              left: BorderSide(
                width: 2,
                color: selected ? palette.primary : Colors.transparent,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: color,
                  border: Border.all(color: palette.border),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  role.label,
                  style: TextStyle(color: palette.text, fontSize: 12.5),
                ),
              ),
              Text(
                colorToHex(color),
                style: AppTheme.mono(size: 11, color: palette.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.palette});

  final CelestialPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      color: p.background,
      padding: const EdgeInsets.all(12),
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          border: Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: p.primary.withValues(alpha: 0.6)),
                ),
              ),
              child: Text(
                'REQUEST',
                style: AppTheme.label(p, size: 10, color: p.text),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Text(
                    'POST',
                    style: AppTheme.mono(
                      size: 11.5,
                      color: p.warning,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 26,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: p.background,
                        border: Border.all(color: p.border),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '{{baseUrl}}',
                              style: TextStyle(color: p.secondary),
                            ),
                            TextSpan(
                              text: '/missions',
                              style: TextStyle(color: p.text),
                            ),
                          ],
                        ),
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.mono(size: 11.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.primary,
                      boxShadow: [
                        BoxShadow(
                          color: p.primary.withValues(alpha: 0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Text(
                      'SEND',
                      style: TextStyle(
                        color: p.primary.computeLuminance() > 0.4
                            ? const Color(0xFF041018)
                            : Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final (label, color) in [
                    ('200 OK', p.success),
                    ('404', p.warning),
                    ('500', p.danger),
                  ])
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        border: Border.all(color: color.withValues(alpha: 0.6)),
                      ),
                      child: Text(
                        label,
                        style: AppTheme.mono(size: 10.5, color: color),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                'Muted helper text for secondary information.',
                style: TextStyle(color: p.textMuted, fontSize: 11.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
