import 'package:flutter/material.dart';

void main() => runApp(const SnowyClientApp());

const Color bg = Color(0xFF080E1B);
const Color panel = Color(0xFF111C2E);
const Color panelSoft = Color(0xFF17263B);
const Color ice = Color(0xFF69D8FF);
const Color muted = Color(0xFF91A4BB);

class SnowyClientApp extends StatelessWidget {
  const SnowyClientApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SnowyClient',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: ice,
          brightness: Brightness.dark,
          surface: bg,
        ),
        useMaterial3: true,
        fontFamily: 'Arial',
      ),
      home: const LauncherShell(),
    );
  }
}

class LauncherShell extends StatefulWidget {
  const LauncherShell({super.key});

  @override
  State<LauncherShell> createState() => _LauncherShellState();
}

class _LauncherShellState extends State<LauncherShell> {
  int selected = 0;

  static const destinations = <_Destination>[
    _Destination('Home', Icons.home_rounded),
    _Destination('Instances', Icons.widgets_rounded),
    _Destination('Mods', Icons.extension_rounded),
    _Destination('Skins', Icons.face_retouching_natural_rounded),
    _Destination('Capes', Icons.dry_cleaning_rounded),
    _Destination('Store', Icons.storefront_rounded),
    _Destination('Profile', Icons.person_rounded),
    _Destination('News', Icons.newspaper_rounded),
    _Destination('Settings', Icons.settings_rounded),
    _Destination('About', Icons.info_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 850;
      return Scaffold(
        body: Row(
          children: [
            if (wide) _Sidebar(
              destinations: destinations,
              selected: selected,
              onSelect: (i) => setState(() => selected = i),
            ),
            Expanded(
              child: Column(
                children: [
                  _TopBar(onSettings: () => setState(() => selected = 8)),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: selected == 0
                          ? const HomeScreen(key: ValueKey('home'))
                          : SectionScreen(
                              key: ValueKey(selected),
                              title: destinations[selected].label,
                              icon: destinations[selected].icon,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                backgroundColor: panel,
                indicatorColor: ice.withValues(alpha: 0.16),
                selectedIndex: selected > 4 ? 0 : selected,
                onDestinationSelected: (i) {
                  if (i == 4) {
                    showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: panel,
                      builder: (sheetContext) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(12),
                          children: [
                            for (var index = 4; index < destinations.length; index++)
                              ListTile(
                                leading: Icon(destinations[index].icon, color: ice),
                                title: Text(destinations[index].label),
                                onTap: () {
                                  Navigator.pop(sheetContext);
                                  setState(() => selected = index);
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  } else {
                    setState(() => selected = i);
                  }
                },
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
                  NavigationDestination(icon: Icon(Icons.widgets_rounded), label: 'Instances'),
                  NavigationDestination(icon: Icon(Icons.extension_rounded), label: 'Mods'),
                  NavigationDestination(icon: Icon(Icons.face_rounded), label: 'Skins'),
                  NavigationDestination(icon: Icon(Icons.menu_rounded), label: 'More'),
                ],
              ),
      );
    });
  }
}

class _Destination {
  final String label;
  final IconData icon;
  const _Destination(this.label, this.icon);
}

class _Sidebar extends StatelessWidget {
  final List<_Destination> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  const _Sidebar({
    required this.destinations,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 232,
      decoration: const BoxDecoration(
        color: Color(0xFF0C1525),
        border: Border(right: BorderSide(color: Color(0xFF1C2B40))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 28, 16, 28),
            child: Row(children: [
              _SnowMark(),
              SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('SNOWYCLIENT', style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                Text('MINECRAFT LAUNCHER', style: TextStyle(
                  fontSize: 9, color: muted, letterSpacing: 1.1)),
              ]),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 0, 12, 10),
            child: Text('WORKSPACE', style: TextStyle(
              color: muted, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: destinations.length,
              itemBuilder: (context, index) {
                final item = destinations[index];
                final active = selected == index;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Material(
                    color: active ? ice.withValues(alpha: 0.13) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onSelect(index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                        child: Row(children: [
                          Icon(item.icon, size: 19, color: active ? ice : muted),
                          const SizedBox(width: 13),
                          Text(item.label, style: TextStyle(
                            color: active ? Colors.white : muted,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                          if (active) ...[
                            const Spacer(),
                            Container(width: 5, height: 5,
                              decoration: const BoxDecoration(color: ice, shape: BoxShape.circle)),
                          ],
                        ]),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF233750)),
            ),
            child: const Row(children: [
              Icon(Icons.cloud_outlined, color: ice, size: 19),
              SizedBox(width: 9),
              Expanded(child: Text('Launcher UI preview', style: TextStyle(fontSize: 11, color: muted))),
            ]),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final VoidCallback onSettings;
  const _TopBar({required this.onSettings});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: Color(0xFF17263A))),
      ),
      child: Row(children: [
        const Text('SNOWY / ', style: TextStyle(color: muted, fontSize: 12)),
        const Text('Launcher', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
          child: const Row(children: [
            Icon(Icons.circle, color: Color(0xFFFFC66D), size: 8),
            SizedBox(width: 7),
            Text('Guest mode', style: TextStyle(fontSize: 11, color: muted)),
          ]),
        ),
        const SizedBox(width: 12),
        IconButton(
          onPressed: onSettings,
          tooltip: 'Settings',
          icon: const Icon(Icons.tune_rounded, color: muted),
        ),
      ]),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 650;
      return SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('WELCOME BACK', style: TextStyle(
                  color: ice, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text('Your next adventure\nstarts here.',
                  style: TextStyle(fontSize: compact ? 29 : 38,
                    height: 1.12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 24),
                _HeroCard(compact: compact),
                const SizedBox(height: 22),
                Wrap(spacing: 12, runSpacing: 12, children: const [
                  _InfoTile(icon: Icons.memory_rounded, label: 'JAVA RUNTIME', value: 'Not configured'),
                  _InfoTile(icon: Icons.person_outline_rounded, label: 'ACCOUNT', value: 'Guest profile'),
                  _InfoTile(icon: Icons.widgets_outlined, label: 'INSTANCES', value: 'No instances yet'),
                ]),
                const SizedBox(height: 28),
                Row(children: [
                  const Text('Discover', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const Spacer(),
                  Text('SNOWYCLIENT', style: TextStyle(
                    color: muted.withValues(alpha: 0.7), fontSize: 10, letterSpacing: 1.4)),
                ]),
                const SizedBox(height: 13),
                const _NewsCard(),
                const SizedBox(height: 24),
                const Text('Quick links', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                const Wrap(spacing: 10, runSpacing: 10, children: [
                  _QuickChip(icon: Icons.extension_rounded, text: 'Browse mods'),
                  _QuickChip(icon: Icons.face_rounded, text: 'Choose a skin'),
                  _QuickChip(icon: Icons.settings_rounded, text: 'Launcher settings'),
                ]),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _HeroCard extends StatelessWidget {
  final bool compact;
  const _HeroCard({required this.compact});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 20 : 28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF173B5B), Color(0xFF12243D), Color(0xFF111B30)],
        ),
        border: Border.all(color: const Color(0xFF315879)),
      ),
      child: Stack(children: [
        Positioned(right: -12, top: -22,
          child: Icon(Icons.ac_unit_rounded, size: compact ? 110 : 170,
            color: ice.withValues(alpha: 0.08))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: ice.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
            child: const Text('✦  READY WHEN YOU ARE',
              style: TextStyle(color: ice, fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 18),
          Text('Minecraft Launcher', style: TextStyle(
            fontSize: compact ? 23 : 29, fontWeight: FontWeight.w800)),
          const SizedBox(height: 7),
          const Text('Create an instance to begin your journey.',
            style: TextStyle(color: Color(0xFFB2C5D9), fontSize: 13)),
          const SizedBox(height: 22),
          Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton.icon(
              onPressed: () => _showNotice(context, 'Instance setup will be added in the next milestone.'),
              style: FilledButton.styleFrom(
                backgroundColor: ice, foregroundColor: const Color(0xFF07111E),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15)),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Create instance', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            OutlinedButton.icon(
              onPressed: () => _showNotice(context, 'Version selection is coming soon.'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF56718B)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15)),
              icon: const Icon(Icons.layers_outlined, size: 18),
              label: const Text('Select version'),
            ),
          ]),
        ]),
      ]),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoTile({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF203149))),
      child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(color: ice.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: ice, size: 19)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 9, letterSpacing: 1)),
          const SizedBox(height: 5),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            overflow: TextOverflow.ellipsis),
        ])),
      ]),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF203149))),
      child: Row(children: [
        Container(width: 48, height: 48,
          decoration: BoxDecoration(
            color: const Color(0xFF183650), borderRadius: BorderRadius.circular(13)),
          child: const Icon(Icons.snowing, color: ice, size: 25)),
        const SizedBox(width: 14),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('A fresh start', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          SizedBox(height: 4),
          Text('SnowyClient is getting ready for its first release.',
            style: TextStyle(color: muted, fontSize: 12)),
        ])),
        const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: muted),
      ]),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _QuickChip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => _showNotice(context, '$text will be available soon.'),
      icon: Icon(icon, size: 17),
      label: Text(text),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFBBD0E5),
        side: const BorderSide(color: Color(0xFF2A405A)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13)),
    );
  }
}

class SectionScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  const SectionScreen({super.key, required this.title, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: panel, borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFF263A53))),
            child: Column(children: [
              Container(width: 72, height: 72,
                decoration: BoxDecoration(
                  color: ice.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(22)),
                child: Icon(icon, color: ice, size: 34)),
              const SizedBox(height: 20),
              Text(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 9),
              Text('$title tools and content will appear here.',
                textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 13)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                decoration: BoxDecoration(
                  color: ice.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(30)),
                child: const Text('COMING IN A FUTURE MILESTONE',
                  style: TextStyle(color: ice, fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SnowMark extends StatelessWidget {
  const _SnowMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38, height: 38,
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [ice, Color(0xFF338EC7)]),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.ac_unit_rounded, color: Color(0xFF07111E), size: 24),
    );
  }
}

void _showNotice(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
}
