import 'dart:async';

import 'package:flutter/material.dart';
import 'package:oasis/providers/auth_provider.dart';
import 'package:oasis/screens/forgot_password_screen.dart';
import 'package:oasis/screens/register_screen.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/services/browser_redirect.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/auth_scaffold.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _googleReady = false;
  bool _githubReady = false;
  bool _providersLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  Future<Map<String, dynamic>> _loadProviders() async {
    final providers = await ApiService.instance.getAuthProviders();
    if (!mounted) return providers;
    setState(() {
      _googleReady = providers['google'] == true;
      _githubReady = providers['github'] == true;
      _providersLoaded = providers['unreachable'] != true;
    });
    return providers;
  }

  Future<void> _startOAuth(String provider) async {
    var ready = provider == 'google' ? _googleReady : _githubReady;
    if (!ready) {
      // Retry once in case Render was waking up when the screen opened.
      final providers = await _loadProviders();
      ready = providers[provider] == true;
      if (!mounted) return;
      if (!ready) {
        final msg = !_providersLoaded
            ? 'Server is waking up or unreachable. Wait a few seconds and try again.'
            : '${provider[0].toUpperCase()}${provider.substring(1)} sign-in is not enabled on the server.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
        return;
      }
    }
    try {
      final url = await ApiService.instance.getOAuthStartUrl(provider);
      if (url.isNotEmpty) {
        await openExternalUrl(url);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _showMagicLinkDialog() async {
    final p = context.oasis;
    final ctrl = TextEditingController(text: _emailController.text.trim());
    String? statusMsg;
    String? devToken;
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => buildOasisDialog(
          context,
          title: const Text('Magic Link sign-in'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Enter your email to receive a passwordless one-click sign-in link.',
                  style: OasisText.caption.copyWith(color: p.textSecondary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: p.textPrimary),
                  decoration: oasisAuthInputDecoration(
                    label: 'Email',
                    icon: Icons.email_outlined,
                    accent: p.accent,
                  ),
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    statusMsg!,
                    style: OasisText.caption.copyWith(color: p.accent),
                  ),
                ],
                if (devToken != null) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await context
                            .read<AuthProvider>()
                            .verifyMagicLink(devToken!);
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                e.toString().replaceFirst('Exception: ', ''),
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Sign in now (dev mode)'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            if (devToken == null)
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        final email = ctrl.text.trim();
                        if (!email.contains('@')) return;
                        setModalState(() => busy = true);
                        try {
                          final res =
                              await ApiService.instance.requestMagicLink(email);
                          setModalState(() {
                            statusMsg = res['message']?.toString() ?? 'Link sent!';
                            devToken = res['dev_token']?.toString();
                            busy = false;
                          });
                        } catch (e) {
                          setModalState(() {
                            statusMsg =
                                e.toString().replaceFirst('Exception: ', '');
                            busy = false;
                          });
                        }
                      },
                child: Text(busy ? 'Sending...' : 'Send link'),
              ),
          ],
        ),
      ),
    ).whenComplete(ctrl.dispose);
  }

  Future<void> _showQrDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _QrLoginDialog(),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      await context.read<AuthProvider>().login(
            _emailController.text.trim(),
            _passwordController.text,
          );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Login failed: ${e.toString().replaceFirst("Exception: ", "")}',
            ),
            backgroundColor: OasisColors.danger.withValues(alpha: 0.9),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final authError = context.watch<AuthProvider>().authError;
    return AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Sign in to your Oasis library',
      footer: Column(
        children: [
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const ForgotPasswordScreen(),
              ),
            ),
            child: Text(
              'Forgot password?',
              style: TextStyle(color: p.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const RegisterScreen()),
            ),
            child: RichText(
              text: TextSpan(
                text: "Don't have an account? ",
                style: TextStyle(color: p.textSecondary),
                children: [
                  TextSpan(
                    text: 'Sign up',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => context.read<AuthProvider>().continueOffline(),
            icon: Icon(
              Icons.wifi_off_rounded,
              size: 16,
              color: p.textTertiary,
            ),
            label: Text(
              'Continue offline',
              style: TextStyle(color: p.textSecondary, fontSize: 13),
            ),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (authError != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: OasisColors.danger.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(OasisRadii.md),
                  border: Border.all(
                    color: OasisColors.danger.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: OasisColors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        authError,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close_rounded, size: 16),
                      color: Colors.white70,
                      onPressed: () =>
                          context.read<AuthProvider>().clearAuthError(),
                    ),
                  ],
                ),
              ),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              style: TextStyle(color: p.textPrimary),
              decoration: oasisAuthInputDecoration(
                label: 'Email',
                icon: Icons.email_outlined,
                accent: p.accent,
              ),
              validator: (v) =>
                  (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: true,
              style: TextStyle(color: p.textPrimary),
              onFieldSubmitted: (_) => _submit(),
              decoration: oasisAuthInputDecoration(
                label: 'Password',
                icon: Icons.lock_outline_rounded,
                accent: p.accent,
              ),
              validator: (v) =>
                  (v == null || v.length < 6) ? 'Minimum 6 characters' : null,
            ),
            const SizedBox(height: 22),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _isLoading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OasisRadii.md),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Text(
                        'Log in',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Divider(color: p.border, height: 1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'OR CONTINUE WITH',
                    style: OasisText.eyebrow
                        .copyWith(color: p.textTertiary, fontSize: 10),
                  ),
                ),
                Expanded(child: Divider(color: p.border, height: 1)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _startOAuth('google'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OasisRadii.md),
                      ),
                    ),
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 22),
                    label: const Text('Google'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _startOAuth('github'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OasisRadii.md),
                      ),
                    ),
                    icon: const Icon(Icons.code_rounded, size: 18),
                    label: const Text('GitHub'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _showMagicLinkDialog,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OasisRadii.md),
                      ),
                    ),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                    label: const Text('Magic Link'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _showQrDialog,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(OasisRadii.md),
                      ),
                    ),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                    label: const Text('QR Sign-in'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QrLoginDialog extends StatefulWidget {
  const _QrLoginDialog();

  @override
  State<_QrLoginDialog> createState() => _QrLoginDialogState();
}

class _QrLoginDialogState extends State<_QrLoginDialog> {
  String? _code;
  String? _shortCode;
  String? _qrUrl;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initSession() async {
    try {
      final data = await ApiService.instance.startQrLogin();
      if (!mounted) return;
      setState(() {
        _code = data['code']?.toString();
        _shortCode = data['short_code']?.toString();
        _qrUrl = data['qr_url']?.toString();
        _error = null;
      });
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _poll(),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _poll() async {
    final code = _code;
    if (code == null) return;
    final res = await ApiService.instance.pollQrLogin(code);
    if (!mounted) return;
    final status = res['status']?.toString();
    if (status == 'approved') {
      _pollTimer?.cancel();
      final auth = context.read<AuthProvider>();
      Navigator.pop(context);
      await auth.completeQrSignIn();
    } else if (status == 'error') {
      _pollTimer?.cancel();
      setState(
        () => _error =
            res['message']?.toString() ?? 'Failed to save sign-in session.',
      );
    } else if (status == 'expired') {
      _pollTimer?.cancel();
      setState(() => _error = 'QR session expired. Tap Refresh.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return buildOasisDialog(
      context,
      title: const Text('QR Sign-in'),
      content: SizedBox(
        width: 280,
        child: _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: OasisText.caption.copyWith(color: p.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _initSession,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh'),
                  ),
                ],
              )
            : _qrUrl == null
                ? const SizedBox(
                    height: 180,
                    child: Center(child: CircularProgressIndicator()),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: QrImageView(
                          data: _qrUrl!,
                          size: 168,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Or enter this code in Profile → Approve device',
                        textAlign: TextAlign.center,
                        style:
                            OasisText.caption.copyWith(color: p.textSecondary),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        _shortCode ?? '',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 5,
                        ),
                      ),
                    ],
                  ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
