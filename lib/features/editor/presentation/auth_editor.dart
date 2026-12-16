import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/variable_suggestions.dart';
import 'package:celestial/features/editor/presentation/variable_text.controller.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:celestial/features/http/data/oauth2.service.dart';
import 'package:celestial/features/workspace/application/environment.providers.dart';
import 'package:celestial/features/workspace/domain/request_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final oauth2ServiceProvider = Provider<OAuth2Service>(
  (ref) => OAuth2Service(signer: ref.read(httpServiceProvider).signer),
);

class AuthEditor extends ConsumerStatefulWidget {
  const AuthEditor({super.key, required this.auth, required this.onChanged});

  final RequestAuth auth;
  final ValueChanged<RequestAuth> onChanged;

  @override
  ConsumerState<AuthEditor> createState() => _AuthEditorState();
}

class _AuthEditorState extends ConsumerState<AuthEditor> {
  final Map<String, VariableTextController> _controllers = {};
  final Set<String> _revealed = {};
  bool _fetching = false;

  static const _descriptions = {
    AuthType.none: 'This request is sent without authorization.',
    AuthType.basic:
        'Sends Authorization: Basic base64(username:password) with every request.',
    AuthType.bearer: 'Sends Authorization: <prefix> <token>.',
    AuthType.apiKey:
        'Adds a key/value pair to the headers or the query string.',
    AuthType.jwt:
        'Signs a fresh HMAC JWT from the payload on every send and attaches it.',
    AuthType.digest:
        'Sends the request, answers the server’s 401 Digest challenge (MD5, SHA-256, -sess, qop auth / auth-int) and retries.',
    AuthType.oauth1:
        'Signs the request with OAuth 1.0a (nonce, timestamp, HMAC or PLAINTEXT signature).',
    AuthType.oauth2:
        'Attaches an access token. Use “Get new access token” to run the selected grant.',
    AuthType.awsSigV4:
        'Signs the request with AWS Signature Version 4 (headers, query and payload hash).',
  };

  VariableTextController _controller(String key) {
    return _controllers.putIfAbsent(
      '${widget.auth.type.name}.$key',
      () => VariableTextController(text: widget.auth.value(key)),
    );
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _set(String key, String value) =>
      widget.onChanged(widget.auth.withValue(key, value));

  void _setMany(Map<String, String> values) {
    for (final entry in values.entries) {
      final controller = _controllers['${widget.auth.type.name}.${entry.key}'];
      if (controller != null && controller.text != entry.value) {
        controller.text = entry.value;
      }
    }
    widget.onChanged(widget.auth.withValues(values));
  }

  RequestAuth _resolved() {
    final variables = ref.read(environmentVariablesProvider);
    final http = ref.read(httpServiceProvider);
    return widget.auth.resolved((value) => http.resolve(value, variables));
  }

  Future<void> _runOAuth({required bool refresh}) async {
    setState(() => _fetching = true);
    try {
      final service = ref.read(oauth2ServiceProvider);
      final token = refresh
          ? await service.refresh(_resolved())
          : await service.fetchToken(_resolved());
      if (!mounted) return;
      _setMany(token.toValues());
      showToast(context, 'Access token received');
    } catch (error) {
      if (mounted) showToast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  void _previewJwt() {
    try {
      final token = ref.read(httpServiceProvider).signer.createJwt(_resolved());
      Clipboard.setData(ClipboardData(text: token));
      showToast(context, 'JWT copied to clipboard');
    } catch (error) {
      showToast(context, error.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final auth = widget.auth;
    final variables = ref.watch(environmentVariablesProvider).keys.toSet();
    for (final controller in _controllers.values) {
      controller
        ..known = variables
        ..variableColor = palette.secondary
        ..missingColor = palette.danger;
    }

    final fields = auth.fields
        .where((f) => f.visibleWhen?.call(auth) ?? true)
        .toList();

    return LayoutBuilder(
      builder: (context, box) {
        final stacked = box.maxWidth < 440;
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            _TypePicker(
              type: auth.type,
              onSelected: (type) => widget.onChanged(auth.copyWith(type: type)),
            ),
            const SizedBox(height: 10),
            Text(
              _descriptions[auth.type]!,
              style: TextStyle(
                color: palette.textMuted,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            if (auth.type == AuthType.none)
              const SizedBox(
                height: 180,
                child: EmptyHint(
                  icon: Icons.lock_open_outlined,
                  title: 'No authorization',
                  message: 'Pick a scheme above to sign this request.',
                ),
              )
            else ...[
              const SizedBox(height: 14),
              for (final field in fields) ...[
                _FieldRow(
                  label: field.label,
                  stacked: stacked,
                  child: _buildInput(field),
                ),
                const SizedBox(height: 10),
              ],
              if (auth.type == AuthType.oauth2) _buildOAuthActions(),
              if (auth.type == AuthType.jwt)
                Align(
                  alignment: Alignment.centerLeft,
                  child: NeonButton(
                    label: 'Copy generated JWT',
                    icon: Icons.key_outlined,
                    outlined: true,
                    compact: true,
                    onPressed: _previewJwt,
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 13, color: palette.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Values support {{variables}}. Auth values are saved in the request file. Keep secrets in an environment to keep them out of git.',
                      style: TextStyle(
                        color: palette.textMuted,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildInput(AuthField field) {
    final palette = context.palette;
    final auth = widget.auth;
    switch (field.kind) {
      case AuthFieldKind.select:
        final current = auth.value(field.key);
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final option in field.options)
              HudChip(
                label: option.replaceAll('_', ' '),
                selected: current == option,
                onTap: () => _set(field.key, option),
              ),
          ],
        );
      case AuthFieldKind.toggle:
        final on = auth.flag(field.key);
        return Align(
          alignment: Alignment.centerLeft,
          child: HudChip(
            label: on ? 'On' : 'Off',
            icon: on ? Icons.toggle_on : Icons.toggle_off_outlined,
            selected: on,
            onTap: () => _set(field.key, on ? 'false' : 'true'),
          ),
        );
      case AuthFieldKind.multiline:
        return VariableSuggestions(
          controller: _controller(field.key),
          onChanged: (value) => _set(field.key, value),
          child: TextField(
            controller: _controller(field.key),
            minLines: 3,
            maxLines: 10,
            style: AppTheme.mono(size: 12.5, color: palette.text, height: 1.45),
            decoration: InputDecoration(
              hintText: field.hint.isEmpty ? null : field.hint,
            ),
            onChanged: (value) => _set(field.key, value),
          ),
        );
      case AuthFieldKind.text || AuthFieldKind.secret:
        final secret = field.kind == AuthFieldKind.secret;
        final revealed = _revealed.contains(field.key);
        return VariableSuggestions(
          controller: _controller(field.key),
          onChanged: (value) => _set(field.key, value),
          child: TextField(
            controller: _controller(field.key),
            obscureText: secret && !revealed,
            enableSuggestions: !secret,
            autocorrect: false,
            style: AppTheme.mono(size: 12.5, color: palette.text),
            decoration: InputDecoration(
              hintText: field.hint.isEmpty
                  ? (field.defaultValue.isEmpty ? null : field.defaultValue)
                  : field.hint,
              suffixIcon: secret
                  ? IconButton(
                      tooltip: revealed ? 'Hide' : 'Show',
                      iconSize: 16,
                      splashRadius: 16,
                      icon: Icon(
                        revealed
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: palette.textMuted,
                      ),
                      onPressed: () => setState(
                        () => revealed
                            ? _revealed.remove(field.key)
                            : _revealed.add(field.key),
                      ),
                    )
                  : null,
            ),
            onChanged: (value) => _set(field.key, value),
          ),
        );
    }
  }

  Widget _buildOAuthActions() {
    final palette = context.palette;
    final auth = widget.auth;
    final expiresAt = DateTime.tryParse(auth.value('expiresAt'))?.toLocal();
    final hasToken = auth.value('accessToken').isNotEmpty;
    final String status;
    final Color statusColor;
    if (!hasToken) {
      status = 'No token yet';
      statusColor = palette.textMuted;
    } else if (expiresAt == null) {
      status = 'Token set · no expiry reported';
      statusColor = palette.success;
    } else if (expiresAt.isBefore(DateTime.now())) {
      status = 'Token expired ${_ago(expiresAt)}';
      statusColor = palette.danger;
    } else {
      status = 'Token expires in ${_until(expiresAt)}';
      statusColor = palette.success;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          NeonButton(
            label: auth.grant == OAuth2Grant.authorizationCode
                ? 'Get new access token (browser)'
                : 'Get new access token',
            icon: Icons.vpn_key_outlined,
            busy: _fetching,
            onPressed: _fetching ? null : () => _runOAuth(refresh: false),
          ),
          if (auth.value('refreshToken').isNotEmpty)
            NeonButton(
              label: 'Refresh',
              icon: Icons.autorenew,
              outlined: true,
              busy: _fetching,
              onPressed: _fetching ? null : () => _runOAuth(refresh: true),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlowDot(color: statusColor, size: 6),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  status,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(size: 11.5, color: statusColor),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _until(DateTime time) => _span(time.difference(DateTime.now()));

  static String _ago(DateTime time) =>
      '${_span(DateTime.now().difference(time))} ago';

  static String _span(Duration duration) {
    if (duration.inDays > 0) return '${duration.inDays}d';
    if (duration.inHours > 0) return '${duration.inHours}h';
    if (duration.inMinutes > 0) return '${duration.inMinutes}m';
    return '${duration.inSeconds}s';
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.stacked,
    required this.child,
  });

  final String label;
  final bool stacked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = Text(
      label.toUpperCase(),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.label(palette, color: palette.textMuted, size: 10),
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [text, const SizedBox(height: 6), child],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Padding(padding: const EdgeInsets.only(top: 12), child: text),
        ),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    );
  }
}

class _TypePicker extends StatelessWidget {
  const _TypePicker({required this.type, required this.onSelected});

  final AuthType type;
  final ValueChanged<AuthType> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<AuthType>(
        tooltip: 'Authorization type',
        position: PopupMenuPosition.under,
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final option in AuthType.values)
            PopupMenuItem(
              value: option,
              height: 34,
              child: Row(
                children: [
                  Icon(
                    option == type
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 15,
                    color: option == type ? palette.primary : palette.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    option.label,
                    style: TextStyle(color: palette.text, fontSize: 13),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: palette.primary.withValues(alpha: 0.08),
            border: Border.all(color: palette.primary.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                type == AuthType.none ? Icons.lock_open : Icons.lock_outline,
                size: 15,
                color: palette.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  type.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.expand_more, size: 16, color: palette.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
