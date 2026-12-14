import 'dart:async';
import '../utils/internet_check.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../utils/pwa_install.dart';
import 'package:provider/provider.dart';
import '../providers/bot_provider.dart';
import '../providers/device_provider.dart';
import '../widgets/fade_in_scale.dart';
import '../widgets/onboarding_tutorial.dart';
import '../widgets/ui/haptic.dart';
import '../widgets/notification_bell.dart';
import '../widgets/email_permission_sheet.dart';
import '../theme.dart';
import 'dashboard_screen.dart';
import 'live_feed_screen.dart';
import 'performance_screen.dart';
import 'controls_screen.dart';
import 'settings_screen.dart';
import 'subscription_screen.dart';
import 'no_internet_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {

  bool _showInstall = false;
  StreamSubscription<void>? _installSub;

  void _initInstallPrompt() {
    if (!kIsWeb || isStandalonePwa) return;
    _installSub = listenPwaInstallAvailable(() {
      if (mounted) setState(() => _showInstall = true);
    });
    // iOS/Safari has no beforeinstallprompt; show hint button in browser mode.
    _showInstall = true;
  }

  Future<void> _handleInstall() async {
    final accepted = await triggerPwaInstall();
    if (!mounted) return;
    if (!accepted && !canInstallPwa) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pwaPlatformHint)));
    }
    if (accepted && mounted) setState(() => _showInstall = false);
  }

  int _currentIndex = 0;
  late PageController _pageController;

  final List<Widget> _screens = const [
    DashboardScreen(),
    LiveFeedScreen(),
    PerformanceScreen(),
    ControlsScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentIndex);
    _initInstallPrompt();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!kIsWeb) {
        final hasInternet = await _checkInternet();
        if (!mounted) return;
        if (!hasInternet) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const NoInternetScreen()),
          );
          return;
        }
      }
      if (!mounted) return;
      context.read<BotProvider>().init();
    });
  }

  Future<bool> _checkInternet() async {
    return hasInternetConnection();
  }

  @override
  void dispose() {
    _installSub?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bp = context.watch<BotProvider>();
    final inTrade = bp.state?.state == 'IN_TRADE';
    final isConnecting = bp.connecting;

    final navTab = bp.navigateToTab;
    if (navTab != null && navTab != _currentIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        bp.clearNavigation();
        if (mounted) {
          setState(() => _currentIndex = navTab);
          _pageController.animateToPage(
            navTab,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }

    if (bp.navigateToSubscription) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        bp.clearSubscriptionNavigation();
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
          );
        }
      });
    }

    if (bp.emailPermissionPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        bp.resolveEmailPermissionPending();
        showModalBottomSheet<EmailPermissionResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: kDarkSurface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => EmailPermissionSheet(email: bp.emailPrefs.email),
        ).then((result) async {
          final allowEmail = result?.allowEmail ?? false;
          final allowPush = result?.allowPush ?? true;
          final allowMarketing = result?.allowMarketing ?? false;
          await bp.updateEmailPrefs(
            allowEmail: allowEmail,
            allowPush: allowPush,
            allowMarketing: allowMarketing,
            sendWelcome: allowEmail,
          );
        });
      });
    }

    final device = context.watch<DeviceProvider>();
    // Keep welcome persistent until email is added, but don't repeat tutorial.
    final showTutorial = !device.tutorialSeen && !device.loading && device.hasTradingEmail;

    return Scaffold(
      backgroundColor: kDarkBg,
      appBar: AppBar(
        leading: const NotificationBell(),
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Text(
            _titles[_currentIndex],
            key: ValueKey(_currentIndex),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, letterSpacing: -0.3),
          ),
        ),
        actions: [
          if (isConnecting)
            FadeInScale(
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 7, height: 7,
                      child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.amber),
                    ),
                    SizedBox(width: 5),
                    Text('CONNECTING', style: TextStyle(color: Colors.amber, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                  ],
                ),
              ),
            ),
          if (inTrade)
            FadeInScale(
              child: Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 7, height: 7,
                      child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.green),
                    ),
                    SizedBox(width: 5),
                    Text('TRADING', style: TextStyle(color: Colors.green, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                  ],
                ),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        children: [
          PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: _screens,
          ),
          if (showTutorial)
            OnboardingTutorial(
              onDismiss: () => device.markTutorialSeen(),
            ),
          if (kIsWeb && _showInstall && !isStandalonePwa)
            Positioned(
              right: 16,
              bottom: 16,
              child: SafeArea(
                child: Material(
                  color: const Color(0xFFD4AF37),
                  elevation: 6,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: _handleInstall,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.download_rounded, color: Colors.black, size: 18),
                          SizedBox(width: 8),
                          Text('Install App', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: kDarkBorder.withValues(alpha: 0.3))),
      ),
      child: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: haptInt((i) {
          setState(() => _currentIndex = i);
          _pageController.animateToPage(
            i,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          );
        }),
        backgroundColor: kDarkSurface,
        selectedItemColor: kGold,
        unselectedItemColor: Colors.grey[600],
        type: BottomNavigationBarType.fixed,
        selectedFontSize: 10,
        unselectedFontSize: 10,
        selectedLabelStyle: const TextStyle(letterSpacing: 0.3, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(letterSpacing: 0.3),
        items: const [
          BottomNavigationBarItem(
            icon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.dashboard_rounded, size: 20)),
            activeIcon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.dashboard_rounded, size: 22)),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.timeline_rounded, size: 20)),
            activeIcon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.timeline_rounded, size: 22)),
            label: 'Live Feed',
          ),
          BottomNavigationBarItem(
            icon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.bar_chart_rounded, size: 20)),
            activeIcon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.bar_chart_rounded, size: 22)),
            label: 'Performance',
          ),
          BottomNavigationBarItem(
            icon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.tune_rounded, size: 20)),
            activeIcon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.tune_rounded, size: 22)),
            label: 'Controls',
          ),
          BottomNavigationBarItem(
            icon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.settings_rounded, size: 20)),
            activeIcon: Padding(padding: EdgeInsets.only(bottom: 4), child: Icon(Icons.settings_rounded, size: 22)),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  static const List<String> _titles = [
    'Dashboard',
    'Live Feed',
    'Performance',
    'Controls',
    'Settings',
  ];
}
