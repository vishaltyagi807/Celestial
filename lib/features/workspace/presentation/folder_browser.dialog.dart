import 'dart:io';

import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

Future<String?> showFolderBrowser(BuildContext context, {String? initialPath}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _FolderBrowserDialog(initialPath: initialPath),
  );
}

class _FolderEntry {
  const _FolderEntry(this.path, this.name, {this.isWorkspace = false});

  final String path;
  final String name;
  final bool isWorkspace;
}

class _FolderBrowserDialog extends StatefulWidget {
  const _FolderBrowserDialog({this.initialPath});

  final String? initialPath;

  @override
  State<_FolderBrowserDialog> createState() => _FolderBrowserDialogState();
}

class _FolderBrowserDialogState extends State<_FolderBrowserDialog> {
  final _pathController = TextEditingController();
  String? _current;
  List<_FolderEntry> _entries = const [];
  String? _error;
  bool _loading = false;

  static String get _home =>
      Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPath;
    _navigate(
      initial != null && Directory(initial).existsSync() ? initial : _home,
    );
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _navigate(String? path) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = path == null ? _drives() : await _list(path);
      if (!mounted) return;
      setState(() {
        _current = path;
        _entries = entries;
        _pathController.text = path ?? '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Cannot open folder: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_FolderEntry> _drives() {
    return [
      for (var code = 67; code <= 90; code++)
        if (Directory('${String.fromCharCode(code)}:\\').existsSync())
          _FolderEntry(
            '${String.fromCharCode(code)}:\\',
            '${String.fromCharCode(code)}:',
          ),
    ];
  }

  Future<List<_FolderEntry>> _list(String path) async {
    final entries = <_FolderEntry>[];
    await for (final entity in Directory(path).list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (name.startsWith('.') || name.startsWith(r'$')) continue;
      final isWorkspace = File(
        p.join(entity.path, WorkspaceRepository.manifestFile),
      ).existsSync();
      entries.add(_FolderEntry(entity.path, name, isWorkspace: isWorkspace));
    }
    entries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return entries;
  }

  void _up() {
    final current = _current;
    if (current == null) return;
    final parent = p.dirname(current);
    if (parent == current) {
      _navigate(Platform.isWindows ? null : current);
    } else {
      _navigate(parent);
    }
  }

  Future<void> _newFolder() async {
    final current = _current;
    if (current == null) return;
    final name = await showTextPrompt(
      context,
      title: 'New folder',
      label: 'Folder name',
      initial: 'celestial-workspace',
      icon: Icons.create_new_folder_outlined,
    );
    if (name == null) return;
    try {
      final path = p.join(current, WorkspaceRepository.sanitize(name));
      await Directory(path).create(recursive: true);
      await _navigate(path);
    } catch (error) {
      if (mounted) setState(() => _error = 'Cannot create folder: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p0 = context.palette;
    final current = _current;
    final isWorkspace =
        current != null &&
        File(p.join(current, WorkspaceRepository.manifestFile)).existsSync();

    return HudDialog(
      title: 'Select workspace folder',
      icon: Icons.folder_open_outlined,
      width: 680,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        NeonButton(
          label: 'Cancel',
          outlined: true,
          color: p0.textMuted,
          onPressed: () => Navigator.of(context).pop(),
        ),
        NeonButton(
          label: isWorkspace ? 'Open workspace' : 'Use this folder',
          icon: Icons.rocket_launch_outlined,
          onPressed: current == null
              ? null
              : () => Navigator.of(context).pop(current),
        ),
      ],
      child: SizedBox(
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                HudIconButton(
                  icon: Icons.arrow_upward,
                  tooltip: 'Up one level',
                  onPressed: current == null ? null : _up,
                ),
                HudIconButton(
                  icon: Icons.home_outlined,
                  tooltip: 'Home',
                  onPressed: () => _navigate(_home),
                ),
                if (Platform.isWindows)
                  HudIconButton(
                    icon: Icons.storage_outlined,
                    tooltip: 'Drives',
                    onPressed: () => _navigate(null),
                  ),
                HudIconButton(
                  icon: Icons.create_new_folder_outlined,
                  tooltip: 'New folder',
                  onPressed: current == null ? null : _newFolder,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pathController,
                    style: AppTheme.mono(size: 12.5, color: p0.text),
                    decoration: const InputDecoration(
                      hintText: 'Type a path and press Enter',
                    ),
                    onSubmitted: (value) {
                      final path = value.trim();
                      if (path.isNotEmpty) _navigate(path);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: p0.danger, fontSize: 12.5),
                ),
              ),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p0.background.withValues(alpha: 0.5),
                  border: Border.all(color: p0.border),
                ),
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _entries.isEmpty
                    ? Center(
                        child: Text(
                          'No sub-folders here',
                          style: TextStyle(color: p0.textMuted),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: _entries.length,
                        itemBuilder: (_, index) => _FolderTile(
                          entry: _entries[index],
                          onOpen: () => _navigate(_entries[index].path),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Requests are stored as plain *.request.json files inside this folder — commit them with git.',
              style: TextStyle(color: p0.textMuted, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderTile extends StatefulWidget {
  const _FolderTile({required this.entry, required this.onOpen});

  final _FolderEntry entry;
  final VoidCallback onOpen;

  @override
  State<_FolderTile> createState() => _FolderTileState();
}

class _FolderTileState extends State<_FolderTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          color: _hover ? p.primary.withValues(alpha: 0.08) : null,
          child: Row(
            children: [
              Icon(
                widget.entry.isWorkspace ? Icons.hub_outlined : Icons.folder,
                size: 16,
                color: widget.entry.isWorkspace ? p.primary : p.secondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.entry.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.text, fontSize: 13),
                ),
              ),
              if (widget.entry.isWorkspace)
                Text(
                  'WORKSPACE',
                  style: AppTheme.label(p, color: p.primary, size: 9.5),
                ),
              Icon(Icons.chevron_right, size: 16, color: p.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
