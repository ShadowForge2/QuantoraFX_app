import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../theme.dart';
import '../../widgets/holographic_overlay.dart';
import '../../providers/device_provider.dart';
import '../../services/security_service.dart';
import '../home_screen.dart';
import '../no_internet_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat(reverse: true);

  late final AnimationController _taglineCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final Animation<double> _taglineFade = CurvedAnimation(
    parent: _taglineCtrl,
    curve: Curves.easeIn,
  );

  static const _title = 'QuantoraFX';
  int _typewriterChars = 0;
  Timer? _twTimer;
  final _emailCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  String? _emailError;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final device = context.read<DeviceProvider>();
      device.markWelcomeShown();
      if ((device.tradingEmail ?? '').isNotEmpty) {
        _emailCtrl.text = device.tradingEmail!;
      }
    });
    _twTimer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      if (_typewriterChars < _title.length) {
        setState(() => _typewriterChars++);
      } else {
        _twTimer?.cancel();
        _taglineCtrl.forward();
      }
    });
  }

  Future<bool> _hasInternet() async {
    try {
      final result = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _onGetStarted(BuildContext context) async {
    HapticFeedback.lightImpact();
    final email = _emailCtrl.text.trim().toLowerCase();
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    if (!valid) {
      setState(
          () => _emailError = 'Enter the same email you use on Capital.com');
      _emailFocus.requestFocus();
      return;
    }

    if (SecurityService.isJailbroken()) {
      if (!context.mounted) return;
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A2E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.security, color: Colors.redAccent, size: 22),
              SizedBox(width: 10),
              Text('Security Risk',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
          content: const Text(
            'This device appears to be rooted or jailbroken.\\n'
            'Trading on a compromised device is not allowed.',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('EXIT',
                  style: TextStyle(color: Color(0xFFD4AF37))),
            ),
          ],
        ),
      );
      return;
    }

    setState(() {
      _checking = true;
      _emailError = null;
    });
    final online = await _hasInternet();
    if (!context.mounted) return;
    if (!online) {
      setState(() => _checking = false);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const NoInternetScreen()),
      );
      return;
    }

    final err = await context.read<DeviceProvider>().saveTradingEmail(email);
    if (!context.mounted) return;
    if (err != null) {
      setState(() {
        _checking = false;
        _emailError = err;
      });
      return;
    }

    setState(() => _checking = false);
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const HomeScreen()),
    );
  }

  @override
  void dispose() {
    _twTimer?.cancel();
    _c.dispose();
    _taglineCtrl.dispose();
    _emailCtrl.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final dy = (_c.value - 0.5) * 12;
          final glowOpacity = 0.3 + _c.value * 0.7;
          return Stack(fit: StackFit.expand, children: [
            Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  radius: 1.2,
                  colors: [Color(0xFF1A1200), Colors.black],
                ),
              ),
            ),
            const HolographicOverlay(),
            Center(
              child: Transform.translate(
                offset: Offset(0, dy),
                child: Opacity(
                  opacity: 0.18 + glowOpacity * 0.12,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00FF88)
                              .withValues(alpha: glowOpacity * 0.25),
                          blurRadius: 20 + glowOpacity * 60,
                          spreadRadius: 10 + glowOpacity * 30,
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/images/robot.png',
                      fit: BoxFit.contain,
                      width: MediaQuery.of(context).size.width * 0.9,
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _title.substring(0, _typewriterChars),
                      style: const TextStyle(
                        color: kGold,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 3,
                      ),
                    ),
                    if (_typewriterChars == _title.length) ...[
                      const SizedBox(height: 8),
                      FadeTransition(
                        opacity: _taglineFade,
                        child: const Text(
                          'Autonomous  •  Intelligent  •  Profitable',
                          style: TextStyle(
                            color: Colors.white54,
                            fontSize: 10,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(14),
                          border:
                              Border.all(color: kGold.withValues(alpha: 0.22)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Trading account email',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _emailCtrl,
                              focusNode: _emailFocus,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 14),
                              cursorColor: kGold,
                              onChanged: (_) {
                                if (_emailError != null)
                                  setState(() => _emailError = null);
                              },
                              decoration: InputDecoration(
                                hintText:
                                    'same email as your Capital.com account',
                                hintStyle: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.28),
                                    fontSize: 12),
                                filled: true,
                                fillColor: Colors.white.withValues(alpha: 0.06),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 12),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(
                                        color: Colors.white
                                            .withValues(alpha: 0.12))),
                                enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: BorderSide(
                                        color: Colors.white
                                            .withValues(alpha: 0.12))),
                                focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    borderSide: const BorderSide(color: kGold)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    color: Colors.amber.shade300, size: 14),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'Use the SAME email as your Capital.com account. This email will identify your account.',
                                    style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 10.5,
                                        height: 1.35),
                                  ),
                                ),
                              ],
                            ),
                            if (_emailError != null) ...[
                              const SizedBox(height: 8),
                              Text(_emailError!,
                                  style: const TextStyle(
                                      color: Colors.redAccent, fontSize: 11)),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ] else
                      const SizedBox(height: 12),
                    if (_typewriterChars == _title.length)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: kGold.withValues(alpha: glowOpacity * 0.4),
                              blurRadius: 8 + glowOpacity * 12,
                              spreadRadius: glowOpacity * 3,
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed:
                              _checking ? null : () => _onGetStarted(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kGold,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 48,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ),
                          child: _checking
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.black))
                              : const Text(
                                  'ACCESS TERMINAL',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    letterSpacing: 2,
                                  ),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
