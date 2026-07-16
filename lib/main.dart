import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:file_picker/file_picker.dart';
import 'sync_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => SyncProvider(),
      child: const AutoClipboardSyncApp(),
    ),
  );
}

class AutoClipboardSyncApp extends StatelessWidget {
  const AutoClipboardSyncApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Auto Clipboard Sync',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        primaryColor: const Color(0xFF2563EB),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          primary: const Color(0xFF2563EB),
          secondary: const Color(0xFF3B82F6),
          background: const Color(0xFFF8FAFC),
        ),
        fontFamily: 'Inter',
        useMaterial3: true,
      ),
      home: const AppLockOrSelector(),
    );
  }
}

// Intercepts app start to check for passcode or biometric requirements
class AppLockOrSelector extends StatefulWidget {
  const AppLockOrSelector({Key? key}) : super(key: key);

  @override
  State<AppLockOrSelector> createState() => _AppLockOrSelectorState();
}

class _AppLockOrSelectorState extends State<AppLockOrSelector> {
  bool _isUnlocked = false;
  bool _checkedLock = false;

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    if (!_checkedLock) {
      // Check if security locks are enabled
      if (sync.passcodeEnabled || sync.biometricEnabled) {
        // Run lock screen
        return AppLockScreen(
          onUnlocked: () {
            setState(() {
              _isUnlocked = true;
              _checkedLock = true;
            });
          },
        );
      } else {
        // Direct entry
        return const AppNavigationSelector();
      }
    }

    return const AppNavigationSelector();
  }
}

// Passcode / Biometric Auth Lock Screen
class AppLockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const AppLockScreen({Key? key, required this.onUnlocked}) : super(key: key);

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final List<String> _enteredPin = [];
  String _errorText = '';

  @override
  void initState() {
    super.initState();
    _triggerBiometrics();
  }

  void _triggerBiometrics() async {
    final sync = Provider.of<SyncProvider>(context, listen: false);
    if (sync.biometricEnabled) {
      final success = await sync.authenticateBiometric();
      if (success) {
        widget.onUnlocked();
      }
    }
  }

  void _onKeyPress(String val) {
    setState(() {
      _errorText = '';
      if (_enteredPin.length < 4) {
        _enteredPin.add(val);
      }
    });

    if (_enteredPin.length == 4) {
      final sync = Provider.of<SyncProvider>(context, listen: false);
      final pinString = _enteredPin.join();
      if (pinString == sync.passcode) {
        widget.onUnlocked();
      } else {
        setState(() {
          _enteredPin.clear();
          _errorText = 'Incorrect Passcode';
        });
      }
    }
  }

  void _onDelete() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin.removeLast();
        _errorText = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(flex: 2),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFEFF6FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded, color: Color(0xFF2563EB), size: 36),
            ),
            const SizedBox(height: 24),
            const Text(
              'Enter Passcode',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 8),
            const Text(
              'Enter your 4-digit PIN to unlock',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 32),
            // Pin indicators
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (index) {
                final isFilled = index < _enteredPin.length;
                return Container(
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isFilled ? const Color(0xFF2563EB) : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF2563EB), width: 2),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            if (_errorText.isNotEmpty)
              Text(_errorText, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
            const Spacer(),
            // Numeric Keypad
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  for (var row in [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9']
                  ]) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: row.map((val) => _buildKeypadButton(val)).toList(),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Biometric button if active
                      sync.biometricEnabled
                          ? IconButton(
                              icon: const Icon(Icons.fingerprint_rounded, size: 28, color: Color(0xFF2563EB)),
                              onPressed: _triggerBiometrics,
                            )
                          : const SizedBox(width: 64),
                      _buildKeypadButton('0'),
                      IconButton(
                        icon: const Icon(Icons.backspace_outlined, size: 24, color: Color(0xFF64748B)),
                        onPressed: _onDelete,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypadButton(String value) {
    return InkWell(
      onTap: () => _onKeyPress(value),
      borderRadius: BorderRadius.circular(32),
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
        ),
      ),
    );
  }
}

// Navigation flow selector
class AppNavigationSelector extends StatefulWidget {
  const AppNavigationSelector({Key? key}) : super(key: key);

  @override
  State<AppNavigationSelector> createState() => _AppNavigationSelectorState();
}

class _AppNavigationSelectorState extends State<AppNavigationSelector> {
  int _appState = 0; // 0: Splash, 1: Onboarding/Main selector

  @override
  void initState() {
    super.initState();
    _runSplash();
  }

  void _runSplash() async {
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() {
        _appState = 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    if (_appState == 0) {
      return const SplashScreen();
    }

    // Bypass onboarding/login if we are already paired to a PC
    if (sync.pairedPcName != null || sync.isConnected) {
      return const MainShell();
    }

    // Otherwise show onboarding/skip connection selection
    return OnboardingScreen(
      onFinished: () {
        // Direct bypass to the main app dashboard (No login wall)
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const MainShell()),
        );
      },
    );
  }
}

// ==========================================
// 1. SPLASH SCREEN (Screen 1)
// ==========================================
class SplashScreen extends StatelessWidget {
  const SplashScreen({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -0.3),
                  radius: 1.2,
                  colors: [Colors.white, Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
                ),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF2563EB).withOpacity(0.3),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      )
                    ],
                  ),
                  child: const Icon(
                    Icons.sync_alt_rounded,
                    color: Colors.white,
                    size: 48,
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Auto Clipboard Sync',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Copy once. Access everywhere.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
                ),
              ),
            ),
          )
        ],
      ),
    );
  }
}

// ==========================================
// 2. ONBOARDING SCREEN (Screens 2-4)
// ==========================================
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onFinished;
  const OnboardingScreen({Key? key, required this.onFinished}) : super(key: key);

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<Map<String, String>> _slides = [
    {
      'title': 'Sync Across\nAll Your Devices',
      'desc': 'Copy text on one device and access it instantly on all your other connected platforms.',
      'icon': 'sync',
    },
    {
      'title': 'All Your Content\nIn One Place',
      'desc': 'Manage text, links, files, and recent images seamlessly in a clean, categorized dashboard.',
      'icon': 'folder',
    },
    {
      'title': 'Secure & Private',
      'desc': 'Your data is transferred locally over your network. No cloud accounts, signups, or tracking.',
      'icon': 'security',
    }
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                itemCount: _slides.length,
                itemBuilder: (context, idx) {
                  final slide = _slides[idx];
                  IconData slideIcon = Icons.sync_rounded;
                  if (slide['icon'] == 'folder') slideIcon = Icons.folder_open_rounded;
                  if (slide['icon'] == 'security') slideIcon = Icons.shield_rounded;

                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(40),
                          ),
                          child: Icon(
                            slideIcon,
                            color: const Color(0xFF2563EB),
                            size: 64,
                          ),
                        ),
                        const SizedBox(height: 48),
                        Text(
                          slide['title']!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          slide['desc']!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            color: Color(0xFF64748B),
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(40.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: List.generate(
                      _slides.length,
                      (idx) => Container(
                        width: _currentPage == idx ? 24 : 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: _currentPage == idx
                              ? const Color(0xFF2563EB)
                              : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      if (_currentPage < _slides.length - 1) {
                        _pageController.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      } else {
                        widget.onFinished();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _currentPage == _slides.length - 1 ? 'Get Started' : 'Next',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  )
                ],
              ),
            )
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 3. MAIN SHELL / NAVIGATION
// ==========================================
class MainShell extends StatefulWidget {
  const MainShell({Key? key}) : super(key: key);

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  final List<Widget> _pages = [
    const HomeDashboardView(),
    const ClipboardChatView(),
    const FileManagerView(),
    const DevicesView(),
    const SettingsView(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Colors.grey.shade100)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: const Color(0xFF2563EB),
          unselectedItemColor: const Color(0xFF94A3B8),
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
          unselectedLabelStyle: const TextStyle(fontSize: 11),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.chat_bubble_outline_rounded),
              label: 'Clipboard',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.folder_open_rounded),
              label: 'Files',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.devices_rounded),
              label: 'Devices',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 4. HOME DASHBOARD VIEW (Screen 6)
// ==========================================
class HomeDashboardView extends StatelessWidget {
  const HomeDashboardView({Key? key}) : super(key: key);

  // File Picker Utility
  void _pickAndUploadFile(BuildContext context) async {
    final sync = Provider.of<SyncProvider>(context, listen: false);
    
    try {
      final FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.any,
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null && file.name.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Encrypting and sending ${file.name}...')),
          );

          await sync.uploadLocalFile(
            file.name,
            file.size,
            file.bytes!,
          );

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('File shared successfully: ${file.name}')),
          );
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error picking file: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hello, Sathvik',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sync.isConnected ? 'Everything is in sync' : 'You are offline (PC disconnected)',
                        style: TextStyle(
                          fontSize: 14,
                          color: sync.isConnected ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.grey.shade100),
                    ),
                    child: const Icon(Icons.notifications_outlined, color: Color(0xFF64748B)),
                  )
                ],
              ),
              const SizedBox(height: 24),

              // Last Copied Card
              const Text(
                'Last Copied',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.02),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ],
                  border: Border.all(color: Colors.grey.shade100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sync.history.isNotEmpty
                          ? sync.history.first.content
                          : 'Clipboard is empty. Copy any text on your phone or PC.',
                      style: const TextStyle(
                        fontSize: 15,
                        color: Color(0xFF1E293B),
                        height: 1.5,
                      ),
                    ),
                    if (sync.history.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: () {
                              sync.copyToLocalClipboard(sync.history.first.content);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Copied to system clipboard')),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Copy Again'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEFF6FF),
                              foregroundColor: const Color(0xFF2563EB),
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          )
                        ],
                      )
                    ]
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Upload File Button Card (Working)
              GestureDetector(
                onTap: () => _pickAndUploadFile(context),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey.shade100),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          color: Color(0xFFEFF6FF),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.cloud_upload_outlined, color: Color(0xFF2563EB)),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Share & Upload File',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Tap to select a document or image to sync',
                              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF2563EB))
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Connected Devices Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Connected Devices',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: const Text('View all', style: TextStyle(color: Color(0xFF2563EB))),
                  )
                ],
              ),
              const SizedBox(height: 8),
              if (sync.isConnected) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Color(0xFFECFDF5), shape: BoxShape.circle),
                    child: const Icon(Icons.laptop_windows, color: Color(0xFF10B981)),
                  ),
                  title: Text(sync.pairedPcName ?? 'My Windows PC', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Online'),
                  trailing: const Text(
                    'Connected',
                    style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold),
                  ),
                ),
              ] else ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(color: Color(0xFFFEF2F2), shape: BoxShape.circle),
                    child: const Icon(Icons.laptop_windows, color: Color(0xFFEF4444)),
                  ),
                  title: const Text('No PC Connected', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Tap to pair via QR code'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const QRScannerView()),
                    );
                  },
                )
              ]
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// 5. CLIPBOARD CHAT STYLE VIEW (Screen 7 & 8)
// ==========================================
class ClipboardChatView extends StatefulWidget {
  const ClipboardChatView({Key? key}) : super(key: key);

  @override
  State<ClipboardChatView> createState() => _ClipboardChatViewState();
}

class _ClipboardChatViewState extends State<ClipboardChatView> {
  String _activeTab = 'All';

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    // Apply Filter Tab
    final filteredHistory = sync.history.where((entry) {
      if (_activeTab == 'All') return true;
      if (_activeTab == 'Text' && entry.type == 'text') return true;
      if (_activeTab == 'Images' && entry.type == 'image') return true;
      if (_activeTab == 'Files' && entry.type == 'file') return true;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clipboard History', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
        actions: [
          if (sync.history.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () {
                sync.clearHistory();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Clipboard history cleared')),
                );
              },
            )
        ],
      ),
      body: Column(
        children: [
          // Filter Tabs
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: ['All', 'Text', 'Images', 'Files'].map((tab) {
                  final isSelected = _activeTab == tab;
                  return GestureDetector(
                    onTap: () => setState(() => _activeTab = tab),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tab,
                        style: TextStyle(
                          color: isSelected ? Colors.white : const Color(0xFF64748B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // Message/Clipboard Stream List
          Expanded(
            child: filteredHistory.isEmpty
                ? const EmptyClipboardState()
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filteredHistory.length,
                    itemBuilder: (context, idx) {
                      final entry = filteredHistory[idx];
                      final isRemote = entry.source == 'remote';

                      IconData contentIcon = Icons.text_snippet_rounded;
                      if (entry.type == 'image') contentIcon = Icons.image_rounded;
                      if (entry.type == 'file') contentIcon = Icons.attach_file_rounded;

                      return Align(
                        alignment: isRemote ? Alignment.centerLeft : Alignment.centerRight,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isRemote ? Colors.white : const Color(0xFF2563EB),
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(16),
                              topRight: const Radius.circular(16),
                              bottomLeft: isRemote ? Radius.zero : const Radius.circular(16),
                              bottomRight: isRemote ? const Radius.circular(16) : Radius.zero,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.01),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              )
                            ],
                            border: isRemote ? Border.all(color: Colors.grey.shade100) : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(contentIcon, size: 16, color: isRemote ? const Color(0xFF2563EB) : Colors.white70),
                                  const SizedBox(width: 6),
                                  Text(
                                    entry.type.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: isRemote ? const Color(0xFF2563EB) : Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ClipboardDetailsView(entry: entry),
                                    ),
                                  );
                                },
                                child: Text(
                                  entry.content,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: isRemote ? const Color(0xFF1E293B) : Colors.white,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    isRemote ? 'From PC' : 'Local Mobile',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isRemote ? const Color(0xFF94A3B8) : Colors.white60,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      sync.copyToLocalClipboard(entry.content);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('Copied to system clipboard')),
                                      );
                                    },
                                    child: Icon(
                                      Icons.copy,
                                      size: 14,
                                      color: isRemote ? const Color(0xFF64748B) : Colors.white70,
                                    ),
                                  )
                                ],
                              )
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// Clipboard Details
class ClipboardDetailsView extends StatelessWidget {
  final ClipboardEntry entry;
  const ClipboardDetailsView({Key? key, required this.entry}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context, listen: false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clipboard Details', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
        actions: [
          IconButton(
            icon: Icon(
              entry.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: entry.favorite ? Colors.amber : null,
            ),
            onPressed: () {
              sync.toggleFavorite(entry.id);
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.grey.shade100),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TYPE: ${entry.type.toUpperCase()}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF2563EB)),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        entry.content,
                        style: const TextStyle(fontSize: 16, height: 1.5, color: Color(0xFF1E293B)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      sync.copyToLocalClipboard(entry.content);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied!')),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('Copy'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      sync.deleteEntry(entry.id);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                    label: const Text('Delete', style: TextStyle(color: Colors.red)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      side: BorderSide(color: Colors.red.shade100),
                    ),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

class EmptyClipboardState extends StatelessWidget {
  const EmptyClipboardState({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(color: Color(0xFFEFF6FF), shape: BoxShape.circle),
            child: const Icon(Icons.content_paste_off_rounded, color: Color(0xFF2563EB), size: 48),
          ),
          const SizedBox(height: 16),
          const Text('Nothing here yet!', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Copy anything to automatically record it here.', style: TextStyle(color: Color(0xFF64748B))),
        ],
      ),
    );
  }
}

// ==========================================
// 6. FILE MANAGER VIEW (Screen 11 - Working categories count)
// ==========================================
class FileManagerView extends StatelessWidget {
  const FileManagerView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    // Filter counts dynamically based on real sync history
    final textsCount = sync.history.where((entry) => entry.type == 'text').length;
    final imagesCount = sync.history.where((entry) => entry.type == 'image').length;
    final filesCount = sync.history.where((entry) => entry.type == 'file').length;

    final categories = [
      {'name': 'Texts', 'count': '$textsCount entries', 'icon': Icons.text_fields_rounded, 'color': Colors.blue},
      {'name': 'Images', 'count': '$imagesCount files', 'icon': Icons.image_rounded, 'color': Colors.purple},
      {'name': 'Documents & Files', 'count': '$filesCount files', 'icon': Icons.description_rounded, 'color': Colors.green},
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Files & Storage', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: categories.length,
        itemBuilder: (context, idx) {
          final cat = categories[idx];
          return Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade100),
            ),
            color: Colors.white,
            child: ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (cat['color'] as Color).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(cat['icon'] as IconData, color: cat['color'] as Color),
              ),
              title: Text(cat['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(cat['count'] as String),
              trailing: const Icon(Icons.chevron_right),
            ),
          );
        },
      ),
    );
  }
}

// ==========================================
// 7. DEVICES VIEW (Screen 12 & 13)
// ==========================================
class DevicesView extends StatelessWidget {
  const DevicesView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Devices', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const QRScannerView()),
              );
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'My Devices',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            const SizedBox(height: 16),
            if (sync.isConnected || sync.pairedPcName != null) ...[
              Card(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade100),
                ),
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: sync.isConnected ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.laptop_windows,
                      color: sync.isConnected ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                  ),
                  title: Text(sync.pairedPcName ?? 'My Windows PC', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(sync.isConnected ? 'Online' : 'Offline'),
                  trailing: IconButton(
                    icon: const Icon(Icons.link_off, color: Colors.red),
                    onPressed: () {
                      sync.disconnect();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Disconnected from PC')),
                      );
                    },
                  ),
                ),
              )
            ] else ...[
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 48),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: const BoxDecoration(color: Color(0xFFEFF6FF), shape: BoxShape.circle),
                      child: const Icon(Icons.link_off_rounded, color: Color(0xFF2563EB), size: 40),
                    ),
                    const SizedBox(height: 16),
                    const Text('No devices paired yet', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    const Text('Scan the QR code on the Windows app to connect.', textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const QRScannerView()),
                        );
                      },
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Scan QR Code'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    )
                  ],
                ),
              )
            ]
          ],
        ),
      ),
    );
  }
}

// QR Code Scanner (Fixed Camera Permission & Blackscreen)
class QRScannerView extends StatefulWidget {
  const QRScannerView({Key? key}) : super(key: key);

  @override
  State<QRScannerView> createState() => _QRScannerViewState();
}

class _QRScannerViewState extends State<QRScannerView> {
  final TextEditingController _manualController = TextEditingController();
  bool _showManualInput = false;
  bool _permissionGranted = false;
  bool _checkingPermission = true;

  @override
  void initState() {
    super.initState();
    _checkCameraPermission();
  }

  Future<void> _checkCameraPermission() async {
    final status = await Permission.camera.status;
    if (status.isGranted) {
      setState(() {
        _permissionGranted = true;
        _checkingPermission = false;
      });
    } else {
      final requestStatus = await Permission.camera.request();
      setState(() {
        _permissionGranted = requestStatus.isGranted;
        _checkingPermission = false;
      });
    }
  }

  void _handleQrData(String qrData) async {
    if (qrData.isEmpty) return;
    final sync = Provider.of<SyncProvider>(context, listen: false);
    final success = await sync.connectWithQr(qrData);
    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Successfully Connected!')),
        );
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to connect. Please verify QR payload.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan pairing QR', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
        actions: [
          IconButton(
            icon: Icon(_showManualInput ? Icons.camera_alt_outlined : Icons.edit_note_outlined),
            onPressed: () {
              setState(() => _showManualInput = !_showManualInput);
            },
          )
        ],
      ),
      body: _showManualInput
          ? Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Manual Connection',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Paste the connection token block generated by your Windows app.',
                    style: TextStyle(color: Color(0xFF64748B)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _manualController,
                    decoration: InputDecoration(
                      hintText: '{"ip":"...","port":52637,"token":"..."}',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    maxLines: 4,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => _handleQrData(_manualController.text.trim()),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Connect'),
                  ),
                ],
              ),
            )
          : _checkingPermission
              ? const Center(child: CircularProgressIndicator())
              : !_permissionGranted
                  ? Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.no_photography_rounded, size: 64, color: Colors.red),
                          const SizedBox(height: 16),
                          const Text(
                            'Camera Permission Required',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Please allow camera permissions to scan pairing QR codes. Alternatively, you can use manual entry.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton(
                            onPressed: _checkCameraPermission,
                            child: const Text('Request Permission'),
                          ),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () => setState(() => _showManualInput = true),
                            child: const Text('Enter Credentials Manually'),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: MobileScanner(
                            onDetect: (capture) {
                              final List<Barcode> barcodes = capture.barcodes;
                              if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                                final rawData = barcodes.first.rawValue!;
                                _handleQrData(rawData);
                              }
                            },
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(24),
                          color: Colors.black87,
                          child: const Center(
                            child: Text(
                              'Position the PC QR code inside the viewfinder window.',
                              style: TextStyle(color: Colors.white, fontSize: 13),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      ],
                    ),
    );
  }
}

// ==========================================
// 8. SETTINGS VIEW (Screen 14 & 15 - Working Passcode Setup)
// ==========================================
class SettingsView extends StatefulWidget {
  const SettingsView({Key? key}) : super(key: key);

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  bool _syncEnabled = true;

  @override
  Widget build(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 12.0, bottom: 8.0, top: 8.0),
            child: Text('General Settings', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
          ),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade100),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Real-time Clipboard Sync', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Synchronize clipboard items automatically'),
                  value: _syncEnabled,
                  onChanged: (val) => setState(() => _syncEnabled = val),
                  activeColor: const Color(0xFF2563EB),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          const Padding(
            padding: EdgeInsets.only(left: 12.0, bottom: 8.0),
            child: Text('Security & Lock', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
          ),
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade100),
            ),
            child: Column(
              children: [
                // Passcode Toggle
                SwitchListTile(
                  title: const Text('Passcode PIN Lock', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Protect app with a 4-digit PIN code'),
                  value: sync.passcodeEnabled,
                  activeColor: const Color(0xFF2563EB),
                  onChanged: (val) {
                    if (val) {
                      _showSetPinDialog(context);
                    } else {
                      sync.setPasscode(null);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Passcode disabled')),
                      );
                    }
                  },
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                // Biometrics Toggle
                SwitchListTile(
                  title: const Text('Biometric Authentication', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: const Text('Unlock with Fingerprint or Face ID'),
                  value: sync.biometricEnabled,
                  activeColor: const Color(0xFF2563EB),
                  onChanged: (val) async {
                    await sync.setBiometricEnabled(val);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(val ? 'Biometrics enabled' : 'Biometrics disabled')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // About Tab
          Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade100),
            ),
            child: ListTile(
              leading: const Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB)),
              title: const Text('About Auto Clipboard Sync', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Version 1.0.0'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AboutAppView()),
                );
              },
            ),
          )
        ],
      ),
    );
  }

  // Dialog to enter passcode
  void _showSetPinDialog(BuildContext context) {
    final sync = Provider.of<SyncProvider>(context, listen: false);
    final pinController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set Passcode PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter a 4-digit passcode PIN to lock the application.'),
            const SizedBox(height: 16),
            TextField(
              controller: pinController,
              keyboardType: TextInputType.number,
              maxLength: 4,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'xxxx',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final pin = pinController.text.trim();
              if (pin.length == 4 && int.tryParse(pin) != null) {
                sync.setPasscode(pin);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Passcode lock enabled!')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('PIN must be exactly 4 digits')),
                );
              }
            },
            child: const Text('Enable'),
          )
        ],
      ),
    );
  }
}

// About App Page
class AboutAppView extends StatelessWidget {
  const AboutAppView({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('About', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: const Color(0xFF0F172A),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(Icons.sync_alt_rounded, color: Colors.white, size: 48),
              ),
              const SizedBox(height: 24),
              const Text('Auto Clipboard Sync', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Version 1.0.0', style: TextStyle(color: Color(0xFF64748B))),
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),
              const Text(
                'Instant local area network clipboard sharing between Android, iOS, and Windows devices.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.5, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 48),
              const Text('© 2026 Auto Clipboard Sync Team', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
