import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// iOS-style Login screen over a bundled lush greenery photograph
/// (works 100% offline in airplane mode, zero gradients, full pill buttons).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    HapticFeedback.mediumImpact();
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (mounted) {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xE81C1C1E)
        : const Color(0xF0FFFFFF);
    final fieldBg = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF2F2F7);
    final textColor = isDark ? Colors.white : Colors.black;
    final mutedColor = isDark ? const Color(0xFF98989D) : const Color(0xFF6C6C70);
    final accent = isDark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Full-bleed greenery image (bundled offline from Unsplash)
          Image.asset(
            'assets/images/greenery_login.jpg',
            fit: BoxFit.cover,
          ),

          // Flat translucent dark overlay for readability (no gradients)
          const ColoredBox(color: Color(0x66000000)),

          // Top branding
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.24),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.55),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      CupertinoIcons.compass,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Welcome to\nTripPack',
                    style: TextStyle(
                      fontSize: 38,
                      height: 1.08,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.0,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your group trips, maps, and timelines — ready even with zero signal.',
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.white.withValues(alpha: 0.90),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom iOS rounded login card
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  MediaQuery.of(context).viewInsets.bottom + 18,
                ),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: isDark ? 0.16 : 0.65),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Sign in to continue',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'No password needed — works offline too.',
                        style: TextStyle(fontSize: 13, color: mutedColor),
                      ),
                      const SizedBox(height: 16),
                      CupertinoTextField(
                        controller: _nameCtrl,
                        placeholder: 'Display name (e.g., Arjun)',
                        prefix: Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: Icon(CupertinoIcons.person, size: 18, color: mutedColor),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        style: TextStyle(fontSize: 15, color: textColor),
                        placeholderStyle: TextStyle(fontSize: 15, color: mutedColor),
                        decoration: BoxDecoration(
                          color: fieldBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 10),
                      CupertinoTextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        placeholder: 'Email (optional for cloud sync)',
                        prefix: Padding(
                          padding: const EdgeInsets.only(left: 14),
                          child: Icon(CupertinoIcons.mail, size: 18, color: mutedColor),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        style: TextStyle(fontSize: 15, color: textColor),
                        placeholderStyle: TextStyle(fontSize: 15, color: mutedColor),
                        decoration: BoxDecoration(
                          color: fieldBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 16),
                      CupertinoButton(
                        color: accent,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        onPressed: _loading ? null : _continue,
                        child: _loading
                            ? const CupertinoActivityIndicator(color: Colors.white)
                            : const Text(
                                'Continue',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                      CupertinoButton(
                        color: fieldBg,
                        borderRadius: BorderRadius.circular(999),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        onPressed: _loading ? null : _continue,
                        child: Text(
                          'Continue as Guest (Offline)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
