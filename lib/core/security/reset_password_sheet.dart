import 'package:app/core/network/dio_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// ====================================================================
// ADMIN: RESET A USER'S PASSWORD
// ====================================================================
// Drop the button on any student / teacher / parent / admin details
// page (school admin or super admin):
//
//   ResetPasswordButton(
//     id: student.id,          // user id OR student/teacher/parent id
//     name: student.fullName,
//     email: student.email,
//   )
//
// Or open the sheet from your own button / menu item:
//   showResetPasswordSheet(context, id: ..., name: ..., email: ...);
//
// API: POST /password-reset/users/{id}  { newPassword?, sendEmail }

const _primary = Color(0xFF091993);
const _textDark = Color(0xFF20232E);

// --------------------------------------------------------------------
// API
// --------------------------------------------------------------------

class PasswordResetOutcome {
  const PasswordResetOutcome({
    required this.password,
    required this.emailSent,
    this.email,
    this.emailError,
  });

  final String password;
  final bool emailSent;
  final String? email;
  final String? emailError;
}

Future<PasswordResetOutcome> _resetPassword(
  WidgetRef ref, {
  required String id,
  String? newPassword,
  required bool sendEmail,
}) async {
  try {
    final res = await ref
        .read(dioClientProvider)
        .dio
        .post(
          '/password-reset/users/$id',
          data: {
            'newPassword': (newPassword ?? '').trim().isEmpty
                ? null
                : newPassword!.trim(),
            'sendEmail': sendEmail,
          },
        );
    final d = res.data is Map ? res.data as Map : const {};
    return PasswordResetOutcome(
      password: '${d['temporaryPassword'] ?? ''}',
      emailSent: d['emailSent'] == true,
      email: d['email'] as String?,
      emailError: d['emailError'] as String?,
    );
  } on DioException catch (e) {
    final data = e.response?.data;
    final message = data is Map && data['message'] is String
        ? data['message'] as String
        : switch (e.response?.statusCode) {
            403 => "You don't have permission to reset this password.",
            404 => 'User not found.',
            _ => 'Could not reset the password. Check your connection.',
          };
    throw Exception(message);
  }
}

// --------------------------------------------------------------------
// BUTTON
// --------------------------------------------------------------------

class ResetPasswordButton extends StatelessWidget {
  const ResetPasswordButton({
    super.key,
    required this.id,
    required this.name,
    this.email,
    this.compact = false,
  });

  final String id;
  final String name;
  final String? email;

  /// true → small icon + text button (for app bars / rows).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    void open() =>
        showResetPasswordSheet(context, id: id, name: name, email: email);

    if (compact) {
      return TextButton.icon(
        onPressed: open,
        style: TextButton.styleFrom(foregroundColor: Colors.orange.shade800),
        icon: const Icon(Icons.lock_reset_rounded, size: 18),
        label: const Text('Reset password'),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        onPressed: open,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.orange.shade800,
          side: BorderSide(color: Colors.orange.shade200),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: const Icon(Icons.lock_reset_rounded, size: 20),
        label: const Text(
          'Reset password',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

Future<void> showResetPasswordSheet(
  BuildContext context, {
  required String id,
  required String name,
  String? email,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _ResetSheet(id: id, name: name, email: email),
  );
}

// --------------------------------------------------------------------
// SHEET: choose → confirm → result
// --------------------------------------------------------------------

class _ResetSheet extends ConsumerStatefulWidget {
  const _ResetSheet({required this.id, required this.name, this.email});

  final String id;
  final String name;
  final String? email;

  @override
  ConsumerState<_ResetSheet> createState() => _ResetSheetState();
}

class _ResetSheetState extends ConsumerState<_ResetSheet> {
  final _password = TextEditingController();

  bool _generate = true;
  late bool _sendEmail = _hasEmail;
  bool _hidden = true;
  bool _busy = false;
  String? _error;
  PasswordResetOutcome? _result;

  bool get _hasEmail => (widget.email ?? '').trim().isNotEmpty;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_generate && _password.text.trim().length < 6) {
      setState(() => _error = 'Use at least 6 characters.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await _resetPassword(
        ref,
        id: widget.id,
        newPassword: _generate ? null : _password.text,
        sendEmail: _sendEmail,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _busy = false;
        _result = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          child: _result == null ? _form() : _done(_result!),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- form

  Widget _form() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _handle(),
        Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.lock_reset_rounded,
                color: Colors.orange.shade800,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reset password',
                    style: TextStyle(
                      color: _textDark,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Generate vs type
        _choice(
          selected: _generate,
          icon: Icons.auto_awesome_rounded,
          title: 'Generate a temporary password',
          subtitle: 'Strong and easy to read out',
          onTap: () => setState(() {
            _generate = true;
            _error = null;
          }),
        ),
        const SizedBox(height: 8),
        _choice(
          selected: !_generate,
          icon: Icons.edit_rounded,
          title: 'Type a new password',
          subtitle: 'Choose it yourself',
          onTap: () => setState(() {
            _generate = false;
            _error = null;
          }),
        ),

        if (!_generate) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            autofocus: true,
            obscureText: _hidden,
            enabled: !_busy,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: InputDecoration(
              labelText: 'New password',
              helperText: 'Upper & lower case, a number and a symbol',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),

        // Email toggle
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          value: _sendEmail,
          activeTrackColor: _primary,
          onChanged: !_hasEmail || _busy
              ? null
              : (v) => setState(() => _sendEmail = v),
          title: const Text(
            'Email the new password to them',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            _hasEmail ? widget.email! : 'No email address on this account',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
        ),

        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: Colors.orange.shade800,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Their old password stops working. A phone that is '
                  'already signed in may stay signed in for a short while.',
                  style: TextStyle(
                    color: Colors.orange.shade900,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: TextStyle(
              color: Colors.red.shade700,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],

        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _busy
                  ? const SizedBox(
                      key: ValueKey('busy'),
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Reset password',
                      key: ValueKey('idle'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _choice({
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _busy ? null : onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFE9ECFF) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? _primary : Colors.grey.shade300,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: selected ? _primary : Colors.grey.shade500),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _textDark,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? _primary : Colors.grey.shade400,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _done(PasswordResetOutcome r) {
    final emailNote = r.emailSent
        ? 'Sent to ${r.email}'
        : _sendEmail
        ? (r.emailError ?? 'The email could not be sent.')
        : 'Not emailed. Give it to them yourself.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _handle(),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_rounded,
              color: Colors.green.shade700,
              size: 34,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Password reset',
          style: TextStyle(
            color: _textDark,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.name,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
        ),
        const SizedBox(height: 18),

        // Password + copy
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF4F5FA),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New password',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(
                      r.password,
                      style: const TextStyle(
                        color: _textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'monospace',
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: r.password));
                  HapticFeedback.selectionClick();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      behavior: SnackBarBehavior.floating,
                      content: Text('Password copied'),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, color: _primary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Email status
        Row(
          children: [
            Icon(
              r.emailSent
                  ? Icons.mark_email_read_rounded
                  : Icons.info_outline_rounded,
              size: 18,
              color: r.emailSent
                  ? Colors.green.shade700
                  : Colors.orange.shade800,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                emailNote,
                style: TextStyle(
                  color: r.emailSent
                      ? Colors.green.shade800
                      : Colors.orange.shade900,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'This password is shown only once.',
          style: TextStyle(color: Colors.grey.shade500, fontSize: 11.5),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              backgroundColor: _primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text(
              'Done',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }

  Widget _handle() => Center(
    child: Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(4),
      ),
    ),
  );
}
