import 'package:flutter/material.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/glass_card.dart';

class AuthScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? footer;
  final bool showBackButton;

  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.footer,
    this.showBackButton = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Scaffold(
      backgroundColor: p.background,
      appBar: showBackButton ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OasisLogoMark(size: 56, accent: p.accent),
                  const SizedBox(height: 18),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: OasisText.pageTitle.copyWith(
                      fontSize: 28,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: OasisText.subtitle.copyWith(color: p.textSecondary),
                  ),
                  const SizedBox(height: 28),
                  GlassCard(
                    borderRadius: OasisRadii.xl,
                    padding: const EdgeInsets.all(22),
                    child: child,
                  ),
                  if (footer != null) ...[
                    const SizedBox(height: 18),
                    footer!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration oasisAuthInputDecoration({
  required String label,
  required IconData icon,
  required Color accent,
}) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, size: 20),
    filled: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(OasisRadii.md),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(OasisRadii.md),
      borderSide: BorderSide(color: accent, width: 1.5),
    ),
    errorStyle: const TextStyle(color: OasisPalette.danger, fontSize: 12),
  );
}
