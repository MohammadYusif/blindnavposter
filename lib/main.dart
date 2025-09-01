// lib/main.dart
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:blind_assist/API/api_service.dart';
import 'package:blind_assist/pages/camera_page.dart';

void main() => runApp(const MyApp());

/* ---------------------- Backend config ---------------------- */
const String kDefaultHost = '172.20.10.3:8000';
const bool   kUseSecureWS = false;

/* ---------------------- App Root ---------------------- */
class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  ThemeMode _themeMode = ThemeMode.dark;
  Locale _locale = const Locale('ar'); // default Arabic; change to 'en' if you prefer

  void _toggleTheme() {
    setState(() {
      _themeMode =
          (_themeMode == ThemeMode.dark) ? ThemeMode.light : ThemeMode.dark;
    });
  }

  void _setLocale(Locale locale) {
    setState(() => _locale = locale);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BlindAssist',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF7C4DFF),
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF7F7FA),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF7C4DFF),
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F1115),
      ),
      // ✅ proper i18n setup
      locale: _locale,
      supportedLocales: const [
        Locale('en'),
        Locale('ar'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: HomePage(
        isDark: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
        locale: _locale,
        onChangeLocale: _setLocale,
      ),
    );
  }
}

/* ---------------------- Home ---------------------- */
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.locale,
    required this.onChangeLocale,
  });
  final bool isDark;
  final VoidCallback onToggleTheme;
  final Locale locale;
  final ValueChanged<Locale> onChangeLocale;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Future<void> _startCamera() async {
    final scheme = kUseSecureWS ? 'wss' : 'ws';
    final passive = ApiService('$scheme://$kDefaultHost/ws/passive');
    final active = ApiService('$scheme://$kDefaultHost/ws/active');

    if (!mounted) return;
    await Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) =>
            CameraPage(apiPassive: passive, apiActive: active),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 220),
      ),
    );
  }

  bool get _isArabic => widget.locale.languageCode == 'ar';

  String _t(String en, String ar) => _isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = widget.isDark;

    return Scaffold(
      // ✅ Use Drawer to avoid overlay-freeze issues
      drawer: _AppDrawer(
        isArabic: _isArabic,
        isDark: widget.isDark,
        onToggleTheme: () {
          Navigator.pop(context); // close drawer
          widget.onToggleTheme();
        },
        onChangeLocale: (Locale loc) {
          Navigator.pop(context); // close drawer
          widget.onChangeLocale(loc);
        },
        onOpenAbout: () {
          Navigator.pop(context); // close drawer
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => AboutPage(isArabic: _isArabic)),
          );
        },
      ),

      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: Builder(
          builder: (ctx) => IconButton(
            tooltip: _t('Menu', 'القائمة'),
            icon: const Icon(Icons.menu_rounded),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: Row(
          children: [
            Icon(Icons.visibility_rounded, color: cs.primary, size: 24),
            const SizedBox(width: 8),
            Text(
              'Rafiq',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.onSurface.withOpacity(.9),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: widget.isDark ? _t('Light mode', 'الوضع الفاتح')
                                   : _t('Dark mode', 'الوضع الداكن'),
            onPressed: widget.onToggleTheme,
            icon: Icon(
              widget.isDark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
          ),
        ],
      ),

      body: Stack(
        fit: StackFit.expand,
        children: [
          // gradient background
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF0F1115), Color(0xFF141821)]
                    : const [Color(0xFFF7F7FA), Color(0xFFEDEDF6)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          // soft blobs
          Positioned(
            left: -40,
            top: -40,
            child: _Blob(
              size: 220,
              colors: [
                cs.primary.withOpacity(isDark ? .20 : .12),
                cs.primaryContainer.withOpacity(isDark ? .10 : .08),
              ],
            ),
          ),
          Positioned(
            right: -30,
            bottom: -30,
            child: _Blob(
              size: 260,
              colors: [
                cs.tertiary.withOpacity(isDark ? .18 : .10),
                cs.surfaceTint.withOpacity(isDark ? .08 : .06),
              ],
            ),
          ),

          SafeArea(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 8),

                  // Welcome
                  Text(
                    _t('👋🏻 Welcome Back', '👋🏻 هلا رجعت!'),
                    style: TextStyle(
                      fontSize: 24,
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Headline
                  Text(
                    _t('Ready when you are', 'جاهزين متى ما قلت'),
                    textAlign: TextAlign.left,
                    style: TextStyle(
                      fontSize: 40,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      letterSpacing: .2,
                      color: cs.onSurface.withOpacity(.97),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Main card
                  _Glass(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('Quick Start', 'تشغيل سريع'),
                          style: TextStyle(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 14),

                        SizedBox(
                          width: double.infinity,
                          height: 58,
                          child: FilledButton.icon(
                            onPressed: _startCamera,
                            icon: const Icon(Icons.camera_alt_rounded),
                            label: Text(
                              _t('Start Camera', 'شغّل الكاميرا'),
                              style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 14),

                        // badges
                        Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              _Badge(
                                icon: Icons.shield_rounded,
                                text: kUseSecureWS
                                    ? _t('Secure: WSS', 'آمن: WSS')
                                    : _t('Standard: WS', 'عادي: WS'),
                                color: Colors.blue,
                              ),
                              const _Badge(
                                icon: Icons.public_rounded,
                                text: kDefaultHost,
                                color: Colors.teal,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Footer
                  Center(
                    child: Opacity(
                      opacity: .75,
                      child: Text(
                        _t(
                          '© ${DateTime.now().year} Rafiq — All rights reserved',
                          '© ${DateTime.now().year} Rafiq — جميع الحقوق محفوظة',
                        ),
                        style: TextStyle(
                            color: cs.onSurfaceVariant, fontSize: 13),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------------- Drawer ---------------------- */
class _AppDrawer extends StatelessWidget {
  const _AppDrawer({
    required this.isArabic,
    required this.isDark,
    required this.onToggleTheme,
    required this.onChangeLocale,
    required this.onOpenAbout,
  });

  final bool isArabic;
  final bool isDark;
  final VoidCallback onToggleTheme;
  final ValueChanged<Locale> onChangeLocale;
  final VoidCallback onOpenAbout;

  String _t(String en, String ar) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // Make Drawer nice and rounded
    return Drawer(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: LinearGradient(
                  colors: [
                    cs.primary.withOpacity(.18),
                    cs.primaryContainer.withOpacity(.10),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: cs.primary.withOpacity(.20),
                    child: Icon(Icons.visibility_rounded,
                        color: cs.primary),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Rafiq',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface.withOpacity(.95),
                    ),
                  ),
                ],
              ),
            ),

            // Items
            ListTile(
              leading: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              ),
              title: Text(_t('Toggle Theme', 'تبديل السمة')),
              onTap: onToggleTheme,
            ),
            ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(_t('Language: English', 'اللغة: العربية')),
              subtitle: Text(_t('Switch to Arabic', 'تحويل للإنجليزية')),
              onTap: () => onChangeLocale(
                  isArabic ? const Locale('en') : const Locale('ar')),
            ),
            const Divider(height: 8),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: Text(_t('About', 'عن التطبيق')),
              onTap: onOpenAbout,
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Opacity(
                opacity: .6,
                child: Text(
                  _t('Version 0.1.0', 'الإصدار 0.1.0'),
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------------- About Page ---------------------- */
class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.isArabic});
  final bool isArabic;

  String _t(String en, String ar) => isArabic ? ar : en;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    // NOTE: Put your KAUST logo at assets/kaust_logo.png and declare in pubspec.
    return Scaffold(
      appBar: AppBar(
        title: Text(_t('About', 'عن التطبيق')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // KAUST logo + title
          Center(
            child: Column(
              children: [
                // Replace with your asset
                SizedBox(
                  height: 120,
                  child: Image.asset(
                    'assets/kaust_logo.png',
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),

          const SizedBox(height: 24),

          _SectionTitle(text: _t('Supervisor', 'المشرف')),
          _CardSurface(
            child: ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text('Dr. Muhammad Mubashar'),
              subtitle: Text(_t(
                'Supervisor & Advisor',
                'المشرف الأكاديمي',
              )),
            ),
          ),

          const SizedBox(height: 18),

          _SectionTitle(text: _t('Team', 'الفريق')),
          _CardSurface(
            child: Column(
              children: const [
                _PersonRow(name: 'Abdulrahman Almejna'),
                _PersonRow(name: 'Hasan Shahid Kamal'),
                _PersonRow(name: 'Rashed Alrushod'),
                _PersonRow(name: 'Hamad Alkalbani'),
                _PersonRow(name: 'Mohammad Albeladi'),
              ],
            ),
          ),

          const SizedBox(height: 18),

          _SectionTitle(text: _t('Project', 'المشروع')),
          _CardSurface(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _t(
                  'An assistive app that provides live descriptions and passive safety alerts to help visually impaired users navigate the world more comfortably.',
                  'تطبيق مساعد يقدّم وصفًا مباشرًا وتنبيهات سلامة تلقائية لمساعدة المكفوفين على التنقل براحة أكبر.',
                ),
                style: TextStyle(
                  color: cs.onSurface.withOpacity(.85),
                  height: 1.35,
                ),
              ),
            ),
          ),

          const SizedBox(height: 18),

          _SectionTitle(text: _t('Acknowledgment', 'شكر وتقدير')),
          _CardSurface(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _t(
                  'Special thanks to KAUST Academy for the continuous support.',
                  'شكر خاص لأكاديمية كاوست على دعمهم المستمر.',
                ),
                style: TextStyle(
                  color: cs.onSurface.withOpacity(.85),
                  height: 1.35,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ---------------------- Small UI Bits ---------------------- */
class _Glass extends StatelessWidget {
  const _Glass({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: cs.surface.withOpacity(.22),
            border: Border.all(color: Colors.white12, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(.20),
                blurRadius: 24,
                spreadRadius: -8,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.colors});
  final double size;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: colors,
          center: Alignment.center,
          radius: 0.85,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text, required this.color});
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: cs.onSurface.withOpacity(.85),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),  
      child: Text(
        text,
        style: TextStyle(
          color: cs.onSurface.withOpacity(.9),
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _CardSurface extends StatelessWidget {
  const _CardSurface({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surface.withOpacity(.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: child,
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.account_circle_rounded),
      title: Text(
        name,
        style: TextStyle(color: cs.onSurface.withOpacity(.95)),
      ),
    );
  }
}















// // lib/main.dart
// import 'dart:ui';
// import 'package:flutter/material.dart';
// import 'package:flutter_localizations/flutter_localizations.dart';
// import 'package:blind_assist/API/api_service.dart';
// import 'package:blind_assist/pages/camera_page.dart';

// void main() => runApp(const MyApp());

// /* ---------------------- Backend config ---------------------- */
// const String kDefaultHost = '172.20.10.3:8000';
// const bool   kUseSecureWS = false;

// /* ---------------------- App Root ---------------------- */
// class MyApp extends StatefulWidget {
//   const MyApp({super.key});
//   @override
//   State<MyApp> createState() => _MyAppState();
// }

// class _MyAppState extends State<MyApp> {
//   ThemeMode _themeMode = ThemeMode.dark;
//   Locale _locale = const Locale('ar'); // default Arabic; change to 'en' if you prefer

//   void _toggleTheme() {
//     setState(() {
//       _themeMode =
//           (_themeMode == ThemeMode.dark) ? ThemeMode.light : ThemeMode.dark;
//     });
//   }

//   void _setLocale(Locale locale) {
//     setState(() => _locale = locale);
//   }

//   @override
//   Widget build(BuildContext context) {
//     return MaterialApp(
//       title: 'BlindAssist',
//       debugShowCheckedModeBanner: false,
//       themeMode: _themeMode,
//       theme: ThemeData(
//         useMaterial3: true,
//         colorSchemeSeed: const Color(0xFF7C4DFF),
//         brightness: Brightness.light,
//         scaffoldBackgroundColor: const Color(0xFFF7F7FA),
//       ),
//       darkTheme: ThemeData(
//         useMaterial3: true,
//         colorSchemeSeed: const Color(0xFF7C4DFF),
//         brightness: Brightness.dark,
//         scaffoldBackgroundColor: const Color(0xFF0F1115),
//       ),
//       // ✅ proper i18n setup
//       locale: _locale,
//       supportedLocales: const [
//         Locale('en'),
//         Locale('ar'),
//       ],
//       localizationsDelegates: const [
//         GlobalMaterialLocalizations.delegate,
//         GlobalWidgetsLocalizations.delegate,
//         GlobalCupertinoLocalizations.delegate,
//       ],
//       home: HomePage(
//         isDark: _themeMode == ThemeMode.dark,
//         onToggleTheme: _toggleTheme,
//         locale: _locale,
//         onChangeLocale: _setLocale,
//       ),
//     );
//   }
// }

// /* ---------------------- Home ---------------------- */
// class HomePage extends StatefulWidget {
//   const HomePage({
//     super.key,
//     required this.isDark,
//     required this.onToggleTheme,
//     required this.locale,
//     required this.onChangeLocale,
//   });
//   final bool isDark;
//   final VoidCallback onToggleTheme;
//   final Locale locale;
//   final ValueChanged<Locale> onChangeLocale;

//   @override
//   State<HomePage> createState() => _HomePageState();
// }

// class _HomePageState extends State<HomePage> {
//   Future<void> _startCamera() async {
//     final scheme = kUseSecureWS ? 'wss' : 'ws';
//     final passive = ApiService('$scheme://$kDefaultHost/ws/passive');
//     final active  = ApiService('$scheme://$kDefaultHost/ws/active');
//     final nav     = ApiService('$scheme://$kDefaultHost/ws/nav');     // ← NEW

//     if (!mounted) return;
//     await Navigator.push(
//       context,
//       PageRouteBuilder(
//         pageBuilder: (_, __, ___) =>
//             CameraPage(apiPassive: passive, apiActive: active, apiNav: nav), // ← pass nav
//         transitionsBuilder: (_, anim, __, child) => FadeTransition(
//           opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
//           child: child,
//         ),
//         transitionDuration: const Duration(milliseconds: 220),
//       ),
//     );
//   }

//   bool get _isArabic => widget.locale.languageCode == 'ar';

//   String _t(String en, String ar) => _isArabic ? ar : en;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     final isDark = widget.isDark;

//     return Scaffold(
//       // ✅ Use Drawer to avoid overlay-freeze issues
//       drawer: _AppDrawer(
//         isArabic: _isArabic,
//         isDark: widget.isDark,
//         onToggleTheme: () {
//           Navigator.pop(context); // close drawer
//           widget.onToggleTheme();
//         },
//         onChangeLocale: (Locale loc) {
//           Navigator.pop(context); // close drawer
//           widget.onChangeLocale(loc);
//         },
//         onOpenAbout: () {
//           Navigator.pop(context); // close drawer
//           Navigator.push(
//             context,
//             MaterialPageRoute(builder: (_) => AboutPage(isArabic: _isArabic)),
//           );
//         },
//       ),

//       appBar: AppBar(
//         backgroundColor: Colors.transparent,
//         elevation: 0,
//         leading: Builder(
//           builder: (ctx) => IconButton(
//             tooltip: _t('Menu', 'القائمة'),
//             icon: const Icon(Icons.menu_rounded),
//             onPressed: () => Scaffold.of(ctx).openDrawer(),
//           ),
//         ),
//         title: Row(
//           children: [
//             Icon(Icons.visibility_rounded, color: cs.primary, size: 24),
//             const SizedBox(width: 8),
//             Text(
//               'Rafiq',
//               style: TextStyle(
//                 fontSize: 18,
//                 fontWeight: FontWeight.w700,
//                 color: cs.onSurface.withOpacity(.9),
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           IconButton(
//             tooltip: widget.isDark ? _t('Light mode', 'الوضع الفاتح')
//                                    : _t('Dark mode', 'الوضع الداكن'),
//             onPressed: widget.onToggleTheme,
//             icon: Icon(
//               widget.isDark
//                   ? Icons.light_mode_rounded
//                   : Icons.dark_mode_rounded,
//             ),
//           ),
//         ],
//       ),

//       body: Stack(
//         fit: StackFit.expand,
//         children: [
//           // gradient background
//           Container(
//             decoration: BoxDecoration(
//               gradient: LinearGradient(
//                 colors: isDark
//                     ? const [Color(0xFF0F1115), Color(0xFF141821)]
//                     : const [Color(0xFFF7F7FA), Color(0xFFEDEDF6)],
//                 begin: Alignment.topLeft,
//                 end: Alignment.bottomRight,
//               ),
//             ),
//           ),
//           // soft blobs
//           Positioned(
//             left: -40,
//             top: -40,
//             child: _Blob(
//               size: 220,
//               colors: [
//                 cs.primary.withOpacity(isDark ? .20 : .12),
//                 cs.primaryContainer.withOpacity(isDark ? .10 : .08),
//               ],
//             ),
//           ),
//           Positioned(
//             right: -30,
//             bottom: -30,
//             child: _Blob(
//               size: 260,
//               colors: [
//                 cs.tertiary.withOpacity(isDark ? .18 : .10),
//                 cs.surfaceTint.withOpacity(isDark ? .08 : .06),
//               ],
//             ),
//           ),

//           SafeArea(
//             child: Padding(
//               padding:
//                   const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   const SizedBox(height: 8),

//                   // Welcome
//                   Text(
//                     _t('👋🏻 Welcome Back', '👋🏻 هلا رجعت!'),
//                     style: TextStyle(
//                       fontSize: 24,
//                       color: cs.onSurfaceVariant,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                   const SizedBox(height: 8),

//                   // Headline
//                   Text(
//                     _t('Ready when you are', 'جاهزين متى ما قلت'),
//                     textAlign: TextAlign.left,
//                     style: TextStyle(
//                       fontSize: 40,
//                       height: 1.05,
//                       fontWeight: FontWeight.w900,
//                       letterSpacing: .2,
//                       color: cs.onSurface.withOpacity(.97),
//                     ),
//                   ),
//                   const SizedBox(height: 28),

//                   // Main card
//                   _Glass(
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text(
//                           _t('Quick Start', 'تشغيل سريع'),
//                           style: TextStyle(
//                             color: cs.onSurfaceVariant,
//                             fontWeight: FontWeight.w600,
//                           ),
//                         ),
//                         const SizedBox(height: 14),

//                         SizedBox(
//                           width: double.infinity,
//                           height: 58,
//                           child: FilledButton.icon(
//                             onPressed: _startCamera,
//                             icon: const Icon(Icons.camera_alt_rounded),
//                             label: Text(
//                               _t('Start Camera', 'شغّل الكاميرا'),
//                               style: const TextStyle(
//                                   fontSize: 17,
//                                   fontWeight: FontWeight.w700),
//                             ),
//                             style: FilledButton.styleFrom(
//                               backgroundColor: cs.primary,
//                               foregroundColor: cs.onPrimary,
//                               shape: RoundedRectangleBorder(
//                                 borderRadius: BorderRadius.circular(16),
//                               ),
//                             ),
//                           ),
//                         ),

//                         const SizedBox(height: 14),

//                         // badges
//                         Center(
//                           child: Wrap(
//                             alignment: WrapAlignment.center,
//                             spacing: 10,
//                             runSpacing: 10,
//                             children: [
//                               _Badge(
//                                 icon: Icons.shield_rounded,
//                                 text: kUseSecureWS
//                                     ? _t('Secure: WSS', 'آمن: WSS')
//                                     : _t('Standard: WS', 'عادي: WS'),
//                                 color: Colors.blue,
//                               ),
//                               const _Badge(
//                                 icon: Icons.public_rounded,
//                                 text: kDefaultHost,
//                                 color: Colors.teal,
//                               ),
//                             ],
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),

//                   const Spacer(),

//                   // Footer
//                   Center(
//                     child: Opacity(
//                       opacity: .75,
//                       child: Text(
//                         _t(
//                           '© ${DateTime.now().year} Rafiq — All rights reserved',
//                           '© ${DateTime.now().year} Rafiq — جميع الحقوق محفوظة',
//                         ),
//                         style: TextStyle(
//                             color: cs.onSurfaceVariant, fontSize: 13),
//                       ),
//                     ),
//                   ),
//                   const SizedBox(height: 10),
//                 ],
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// /* ---------------------- Drawer ---------------------- */
// class _AppDrawer extends StatelessWidget {
//   const _AppDrawer({
//     required this.isArabic,
//     required this.isDark,
//     required this.onToggleTheme,
//     required this.onChangeLocale,
//     required this.onOpenAbout,
//   });

//   final bool isArabic;
//   final bool isDark;
//   final VoidCallback onToggleTheme;
//   final ValueChanged<Locale> onChangeLocale;
//   final VoidCallback onOpenAbout;

//   String _t(String en, String ar) => isArabic ? ar : en;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     // Make Drawer nice and rounded
//     return Drawer(
//       shape: const RoundedRectangleBorder(
//         borderRadius: BorderRadius.horizontal(right: Radius.circular(20)),
//       ),
//       child: SafeArea(
//         child: Column(
//           children: [
//             // Header
//             Container(
//               margin: const EdgeInsets.all(12),
//               padding: const EdgeInsets.all(16),
//               decoration: BoxDecoration(
//                 borderRadius: BorderRadius.circular(16),
//                 gradient: LinearGradient(
//                   colors: [
//                     cs.primary.withOpacity(.18),
//                     cs.primaryContainer.withOpacity(.10),
//                   ],
//                   begin: Alignment.topLeft,
//                   end: Alignment.bottomRight,
//                 ),
//               ),
//               child: Row(
//                 children: [
//                   CircleAvatar(
//                     radius: 22,
//                     backgroundColor: cs.primary.withOpacity(.20),
//                     child: Icon(Icons.visibility_rounded,
//                         color: cs.primary),
//                   ),
//                   const SizedBox(width: 12),
//                   Text(
//                     'Rafiq',
//                     style: TextStyle(
//                       fontSize: 18,
//                       fontWeight: FontWeight.w800,
//                       color: cs.onSurface.withOpacity(.95),
//                     ),
//                   ),
//                 ],
//               ),
//             ),

//             // Items
//             ListTile(
//               leading: Icon(
//                 isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
//               ),
//               title: Text(_t('Toggle Theme', 'تبديل السمة')),
//               onTap: onToggleTheme,
//             ),
//             ListTile(
//               leading: const Icon(Icons.translate_rounded),
//               title: Text(_t('Language: English', 'اللغة: العربية')),
//               subtitle: Text(_t('Switch to Arabic', 'تحويل للإنجليزية')),
//               onTap: () => onChangeLocale(
//                   isArabic ? const Locale('en') : const Locale('ar')),
//             ),
//             const Divider(height: 8),
//             ListTile(
//               leading: const Icon(Icons.info_outline_rounded),
//               title: Text(_t('About', 'عن التطبيق')),
//               onTap: onOpenAbout,
//             ),
//             const Spacer(),
//             Padding(
//               padding: const EdgeInsets.only(bottom: 16),
//               child: Opacity(
//                 opacity: .6,
//                 child: Text(
//                   _t('Version 0.1.0', 'الإصدار 0.1.0'),
//                   style: const TextStyle(fontSize: 12.5),
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

// /* ---------------------- About Page ---------------------- */
// class AboutPage extends StatelessWidget {
//   const AboutPage({super.key, required this.isArabic});
//   final bool isArabic;

//   String _t(String en, String ar) => isArabic ? ar : en;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;

//     // NOTE: Put your KAUST logo at assets/kaust_logo.png and declare in pubspec.
//     return Scaffold(
//       appBar: AppBar(
//         title: Text(_t('About', 'عن التطبيق')),
//       ),
//       body: ListView(
//         padding: const EdgeInsets.all(20),
//         children: [
//           // KAUST logo + title
//           Center(
//             child: Column(
//               children: [
//                 // Replace with your asset
//                 SizedBox(
//                   height: 120,
//                   child: Image.asset(
//                     'assets/kaust_logo.png',
//                     fit: BoxFit.contain,
//                   ),
//                 ),
//                 const SizedBox(height: 12),
//               ],
//             ),
//           ),

//           const SizedBox(height: 24),

//           _SectionTitle(text: _t('Supervisor', 'المشرف')),
//           _CardSurface(
//             child: ListTile(
//               leading: const Icon(Icons.person_rounded),
//               title: Text('Dr. Muhammad Mubashar'),
//               subtitle: Text(_t(
//                 'Supervisor & Advisor',
//                 'المشرف الأكاديمي',
//               )),
//             ),
//           ),

//           const SizedBox(height: 18),

//           _SectionTitle(text: _t('Team', 'الفريق')),
//           _CardSurface(
//             child: Column(
//               children: const [
//                 _PersonRow(name: 'Abdulrahman Almejna'),
//                 _PersonRow(name: 'Hasan Shahid Kamal'),
//                 _PersonRow(name: 'Rashed Alrushod'),
//                 _PersonRow(name: 'Hamad Alkalbani'),
//                 _PersonRow(name: 'Mohammad Albeladi'),
//               ],
//             ),
//           ),

//           const SizedBox(height: 18),

//           _SectionTitle(text: _t('Project', 'المشروع')),
//           _CardSurface(
//             child: Padding(
//               padding: const EdgeInsets.all(12),
//               child: Text(
//                 _t(
//                   'An assistive app that provides live descriptions and passive safety alerts to help visually impaired users navigate the world more comfortably.',
//                   'تطبيق مساعد يقدّم وصفًا مباشرًا وتنبيهات سلامة تلقائية لمساعدة المكفوفين على التنقل براحة أكبر.',
//                 ),
//                 style: TextStyle(
//                   color: cs.onSurface.withOpacity(.85),
//                   height: 1.35,
//                 ),
//               ),
//             ),
//           ),

//           const SizedBox(height: 18),

//           _SectionTitle(text: _t('Acknowledgment', 'شكر وتقدير')),
//           _CardSurface(
//             child: Padding(
//               padding: const EdgeInsets.all(12),
//               child: Text(
//                 _t(
//                   'Special thanks to KAUST Academy for the continuous support.',
//                   'شكر خاص لأكاديمية كاوست على دعمهم المستمر.',
//                 ),
//                 style: TextStyle(
//                   color: cs.onSurface.withOpacity(.85),
//                   height: 1.35,
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// /* ---------------------- Small UI Bits ---------------------- */
// class _Glass extends StatelessWidget {
//   const _Glass({required this.child});
//   final Widget child;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     return ClipRRect(
//       borderRadius: BorderRadius.circular(18),
//       child: BackdropFilter(
//         filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
//         child: Container(
//           width: double.infinity,
//           padding: const EdgeInsets.all(16),
//           decoration: BoxDecoration(
//             borderRadius: BorderRadius.circular(18),
//             color: cs.surface.withOpacity(.22),
//             border: Border.all(color: Colors.white12, width: 1),
//             boxShadow: [
//               BoxShadow(
//                 color: Colors.black.withOpacity(.20),
//                 blurRadius: 24,
//                 spreadRadius: -8,
//                 offset: const Offset(0, 12),
//               ),
//             ],
//           ),
//           child: child,
//         ),
//       ),
//     );
//   }
// }

// class _Blob extends StatelessWidget {
//   const _Blob({required this.size, required this.colors});
//   final double size;
//   final List<Color> colors;

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       width: size,
//       height: size,
//       decoration: BoxDecoration(
//         shape: BoxShape.circle,
//         gradient: RadialGradient(
//           colors: colors,
//           center: Alignment.center,
//           radius: 0.85,
//         ),
//       ),
//     );
//   }
// }

// class _Badge extends StatelessWidget {
//   const _Badge({required this.icon, required this.text, required this.color});
//   final IconData icon;
//   final String text;
//   final Color color;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
//       decoration: BoxDecoration(
//         color: color.withOpacity(.15),
//         borderRadius: BorderRadius.circular(12),
//         border: Border.all(color: color.withOpacity(.35)),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(icon, size: 16, color: color),
//           const SizedBox(width: 6),
//           Text(
//             text,
//             style: TextStyle(
//               color: cs.onSurface.withOpacity(.85),
//               fontSize: 12.5,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// class _SectionTitle extends StatelessWidget {
//   const _SectionTitle({required this.text});
//   final String text;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 8),  
//       child: Text(
//         text,
//         style: TextStyle(
//           color: cs.onSurface.withOpacity(.9),
//           fontSize: 18,
//           fontWeight: FontWeight.w800,
//         ),
//       ),
//     );
//   }
// }

// class _CardSurface extends StatelessWidget {
//   const _CardSurface({required this.child});
//   final Widget child;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     return Container(
//       decoration: BoxDecoration(
//         color: cs.surface.withOpacity(.25),
//         borderRadius: BorderRadius.circular(14),
//         border: Border.all(color: Colors.white12),
//       ),
//       child: child,
//     );
//   }
// }

// class _PersonRow extends StatelessWidget {
//   const _PersonRow({required this.name});
//   final String name;

//   @override
//   Widget build(BuildContext context) {
//     final cs = Theme.of(context).colorScheme;
//     return ListTile(
//       dense: true,
//       leading: const Icon(Icons.account_circle_rounded),
//       title: Text(
//         name,
//         style: TextStyle(color: cs.onSurface.withOpacity(.95)),
//       ),
//     );
//   }
// }