import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'core/models/launcher_instance.dart';
import 'core/services/modpack_installer.dart';
import 'core/storage/instance_repository.dart';

final ValueNotifier<Color> snowyAccent = ValueNotifier<Color>(const Color(0xFF69D8FF));
final ValueNotifier<String> snowyThemeName = ValueNotifier<String>('Midnight Ice');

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
    return ValueListenableBuilder<Color>(
      valueListenable: snowyAccent,
      builder: (context, accent, _) => MaterialApp(
      title: 'SnowyClient',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          surface: bg,
        ),
        useMaterial3: true,
        fontFamily: 'Arial',
      ),
      home: const LauncherShell(),
    ));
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
    _Destination('Wardrobe', Icons.checkroom_rounded),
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
                  _TopBar(onSettings: () => setState(() => selected = 7)),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: selected == 0
                          ? const HomeScreen(key: ValueKey('home'))
                          : selected == 1
                              ? const InstancesScreen(key: ValueKey('instances'))
                              : selected == 3
                                  ? const WardrobeScreen(key: ValueKey('wardrobe'))
                              : selected == 7
                                  ? const SettingsScreen(key: ValueKey('settings'))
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
                selectedIndex: selected > 3 ? 0 : selected,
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
                  NavigationDestination(icon: Icon(Icons.checkroom_rounded), label: 'Wardrobe'),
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


class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const presets = <String, Color>{
    'Midnight Ice': Color(0xFF69D8FF),
    'Aurora Violet': Color(0xFFB49AFF),
    'Emerald Frost': Color(0xFF65E0B0),
    'Sunset Coral': Color(0xFFFF9A83),
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('PERSONALIZE YOUR LAUNCHER', style: TextStyle(
              color: ice, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Appearance & themes', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Choose an accent palette for your SnowyClient interface.',
              style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 22),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF263A53))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('COLOR THEMES', style: TextStyle(
                  color: muted, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
                const SizedBox(height: 15),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final entry in presets.entries)
                    ValueListenableBuilder<String>(
                      valueListenable: snowyThemeName,
                      builder: (context, current, _) {
                        final active = current == entry.key;
                        return InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: () {
                            snowyThemeName.value = entry.key;
                            snowyAccent.value = entry.value;
                          },
                          child: Container(
                            width: 158,
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: panelSoft, borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: active ? entry.value : const Color(0xFF2A405A),
                                width: active ? 2 : 1)),
                            child: Row(children: [
                              Container(width: 25, height: 25, decoration: BoxDecoration(
                                color: entry.value, shape: BoxShape.circle)),
                              const SizedBox(width: 9),
                              Expanded(child: Text(entry.key, style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700))),
                              if (active) Icon(Icons.check_circle_rounded, color: entry.value, size: 17),
                            ]),
                          ),
                        );
                      },
                    ),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF263A53))),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('BRANDING', style: TextStyle(
                  color: muted, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
                SizedBox(height: 12),
                Row(children: [
                  _SnowMark(),
                  SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('SnowyClient', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    SizedBox(height: 3),
                    Text('Original Minecraft launcher', style: TextStyle(color: muted, fontSize: 11)),
                  ])),
                  Text('v0.1.0', style: TextStyle(color: muted, fontSize: 11)),
                ]),
              ]),
            ),
            const SizedBox(height: 16),
            const Text('Theme selection currently applies instantly for this session. Saving preferences between app restarts will be added next.',
              style: TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
      ),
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


class InstancesScreen extends StatefulWidget {
  const InstancesScreen({super.key});

  @override
  State<InstancesScreen> createState() => _InstancesScreenState();
}

class _InstancesScreenState extends State<InstancesScreen> {
  final InstanceRepository _repository = InstanceRepository();
  final List<LauncherInstance> instances = [];
  String filter = 'All';
  bool loading = true;
  String? storageError;

  @override
  void initState() {
    super.initState();
    _loadInstances();
  }

  Future<void> _loadInstances() async {
    try {
      final saved = await _repository.loadAll();
      if (!mounted) return;
      setState(() {
        instances
          ..clear()
          ..addAll(saved);
        loading = false;
        storageError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loading = false;
        storageError = 'Could not read saved instances: $error';
      });
    }
  }

  Future<void> _createInstance() async {
    final nameController = TextEditingController();
    String version = '1.21.11';
    String loader = 'Vanilla';
    final result = await showDialog<LauncherInstance>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: panel,
          title: const Text('Create instance'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Instance name', hintText: 'My Minecraft'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: version,
              decoration: const InputDecoration(labelText: 'Minecraft version'),
              items: ['1.21.11', '1.21.4', '1.20.1', '1.19.4']
                  .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) => setDialogState(() => version = v ?? version),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: loader,
              decoration: const InputDecoration(labelText: 'Mod loader'),
              items: ['Vanilla', 'Fabric', 'Forge', 'NeoForge']
                  .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) => setDialogState(() => loader = v ?? loader),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(dialogContext, LauncherInstance(
                  id: DateTime.now().microsecondsSinceEpoch.toString(),
                  name: name,
                  minecraftVersion: version,
                  loader: loader,
                  createdAt: DateTime.now(),
                ));
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    if (result == null || !mounted) return;
    try {
      await _repository.upsert(result);
      if (!mounted) return;
      setState(() {
        instances.removeWhere((item) => item.id == result.id);
        instances.add(result);
        storageError = null;
      });
      _showNotice(context, 'Instance saved on this device.');
    } catch (error) {
      if (mounted) _showNotice(context, 'Could not save instance: $error');
    }
  }

  Future<void> _deleteInstance(LauncherInstance instance) async {
    try {
      await _repository.delete(instance.id);
      if (!mounted) return;
      setState(() => instances.removeWhere((item) => item.id == instance.id));
      _showNotice(context, 'Instance removed.');
    } catch (error) {
      if (mounted) _showNotice(context, 'Could not remove instance: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = instances.where((item) => filter == 'All' || item.loader == filter).toList();
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 650;
      return SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('YOUR GAME PROFILES', style: TextStyle(
                color: ice, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('Instances', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Your profiles are saved locally on this device.',
                style: TextStyle(color: muted, fontSize: 13)),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ModpacksScreen())),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Browse Modrinth modpacks'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ice, side: const BorderSide(color: Color(0xFF315879)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13)),
              ),
              const SizedBox(height: 20),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final item in ['All', 'Vanilla', 'Fabric', 'Forge', 'NeoForge'])
                  ChoiceChip(
                    label: Text(item),
                    selected: filter == item,
                    onSelected: (_) => setState(() => filter = item),
                    selectedColor: ice.withValues(alpha: 0.2),
                    side: BorderSide(color: filter == item ? ice : const Color(0xFF2A405A)),
                    labelStyle: TextStyle(color: filter == item ? ice : muted, fontSize: 12),
                  ),
              ]),
              const SizedBox(height: 16),
              if (loading)
                const Center(child: Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(),
                ))
              else if (storageError != null)
                Text(storageError!, style: const TextStyle(color: Colors.orangeAccent))
              else ...[
                for (final instance in visible) ...[
                  _InstanceTile(
                    instance: instance,
                    onLaunch: () => _showNotice(context,
                      'This profile is saved. Minecraft installation and launching are not connected yet.'),
                    onDelete: () => _deleteInstance(instance),
                  ),
                  const SizedBox(height: 10),
                ],
                if (visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: Text('No saved instances yet. Create your first profile.',
                      textAlign: TextAlign.center, style: TextStyle(color: muted))),
                  ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: compact ? double.infinity : 260,
                child: FilledButton.icon(
                  onPressed: loading ? null : _createInstance,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Create instance'),
                  style: FilledButton.styleFrom(
                    backgroundColor: ice, foregroundColor: const Color(0xFF07111E),
                    padding: const EdgeInsets.symmetric(vertical: 15)),
                ),
              ),
              const SizedBox(height: 18),
              const Text('Profiles are stored locally. Game files, loader installation and launching are separate upcoming steps.',
                style: TextStyle(color: muted, fontSize: 11)),
            ]),
          ),
        ),
      );
    });
  }
}

class _InstanceTile extends StatelessWidget {
  final LauncherInstance instance;
  final VoidCallback onLaunch;
  final VoidCallback onDelete;
  const _InstanceTile({required this.instance, required this.onLaunch, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF243951))),
      child: Row(children: [
        Container(
          width: 48, height: 48,
          decoration: BoxDecoration(color: const Color(0xFF203B36), borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.grass_rounded, color: Color(0xFF8AD68D), size: 26),
        ),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(instance.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 4),
          Text('${instance.loader} • Minecraft ${instance.minecraftVersion}',
            style: const TextStyle(color: muted, fontSize: 11)),
        ])),
        IconButton(
          onPressed: onDelete,
          tooltip: 'Delete profile',
          icon: const Icon(Icons.delete_outline_rounded, color: muted, size: 21),
        ),
        IconButton(
          onPressed: onLaunch,
          tooltip: 'Launch (preview)',
          icon: const Icon(Icons.play_circle_fill_rounded, color: ice, size: 30),
        ),
      ]),
    );
  }
}


class WardrobeScreen extends StatefulWidget {
  const WardrobeScreen({super.key});

  @override
  State<WardrobeScreen> createState() => _WardrobeScreenState();
}

class _WardrobeScreenState extends State<WardrobeScreen> {
  int tab = 0;
  int selectedSkin = 0;
  int selectedCape = 0;
  String? usernameSkinUuid;
  String? usernameSkinName;

  static const skins = ['Snow Explorer', 'Frost Knight', 'Aurora'];
  static const capes = ['Snowfall', 'Ice Wings', 'Aurora Cape'];

  Future<void> _lookupUsernameSkin() async {
    final controller = TextEditingController();
    String? error;
    bool loading = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refreshDialog) => AlertDialog(
          backgroundColor: panel,
          title: const Text('Skins from username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Enter a Minecraft Java username to preview its current skin.',
                style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 16,
                textCapitalization: TextCapitalization.none,
                decoration: const InputDecoration(
                  labelText: 'Minecraft username', hintText: 'Notch', counterText: '',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Color(0xFFFF9B9B), fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: loading ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: loading ? null : () async {
                final username = controller.text.trim();
                if (!RegExp(r'^[A-Za-z0-9_]{3,16}
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 650;
    final items = tab == 0 ? skins : capes;
    final selectedItem = tab == 0 ? selectedSkin : selectedCape;
    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('CUSTOMIZE YOUR LOOK', style: TextStyle(
              color: ice, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Wardrobe', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Manage your Minecraft skins and capes in one place.',
              style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: panel, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF263A53))),
              child: Row(children: [
                Container(
                  width: compact ? 92 : 126, height: compact ? 124 : 158,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: [Color(0xFF183D5A), Color(0xFF111C2E)]),
                    borderRadius: BorderRadius.circular(15)),
                  child: Center(
                    child: tab == 0 && usernameSkinUuid != null
                        ? Image.network(
                            'https://crafatar.com/renders/body/' + usernameSkinUuid! + '?overlay',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: muted, size: 38),
                          )
                        : _PixelCharacter(cape: tab == 1 || selectedCape > 0),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('PLAYER PREVIEW', style: TextStyle(
                    color: muted, fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(tab == 0 ? (usernameSkinName ?? skins[selectedSkin]) : capes[selectedCape],
                    style: TextStyle(fontSize: compact ? 16 : 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(tab == 0 ? (usernameSkinName != null ? 'Skin from username' : 'Selected skin') : 'Selected cape',
                    style: const TextStyle(color: muted, fontSize: 11)),
                  const SizedBox(height: 13),
                  FilledButton.icon(
                    onPressed: () => _showNotice(context,
                      'Equipping will work after Minecraft account and cosmetics sync are connected.'),
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: const Text('Equip'),
                    style: FilledButton.styleFrom(
                      backgroundColor: ice, foregroundColor: const Color(0xFF07111E)),
                  ),
                ])),
              ]),
            ),
            const SizedBox(height: 20),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Skins'), icon: Icon(Icons.face_rounded)),
                ButtonSegment(value: 1, label: Text('Capes'), icon: Icon(Icons.dry_cleaning_rounded)),
              ],
              selected: {tab},
              onSelectionChanged: (value) => setState(() => tab = value.first),
              style: SegmentedButton.styleFrom(
                foregroundColor: muted, selectedForegroundColor: ice,
                selectedBackgroundColor: ice.withValues(alpha: 0.13)),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (var i = 0; i < items.length; i++)
                _WardrobeItem(
                  title: items[i],
                  icon: tab == 0 ? Icons.face_rounded : Icons.dry_cleaning_rounded,
                  selected: selectedItem == i,
                  onTap: () => setState(() {
                    if (tab == 0) {
                      selectedSkin = i;
                    } else {
                      selectedCape = i;
                    }
                  }),
                ),
            ]),
            const SizedBox(height: 18),
            if (tab == 0) ...[
              OutlinedButton.icon(
                onPressed: _lookupUsernameSkin,
                icon: const Icon(Icons.person_search_rounded),
                label: const Text('Skins from username'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ice,
                  side: const BorderSide(color: Color(0xFF315879)),
                  padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14)),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              onPressed: () => _showNotice(context,
                tab == 0 ? 'Skin import will be added with file picker support.' :
                'Cape selection and account sync will be added in a future milestone.'),
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 0 ? 'Import skin' : 'Add cape'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ice, side: const BorderSide(color: Color(0xFF315879)),
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14)),
            ),
            const SizedBox(height: 14),
            const Text('Username lookup previews public Minecraft Java skins only. Equipping and account skin changes are not connected yet.',
              style: TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}

).hasMatch(username)) {
                  refreshDialog(() => error = 'Enter a valid 3–16 character Java username.');
                  return;
                }
                refreshDialog(() { loading = true; error = null; });
                try {
                  final uri = Uri.https('api.mojang.com', '/users/profiles/minecraft/' + username);
                  final response = await http.get(uri, headers: {
                    'User-Agent': 'SnowyClient/0.1.0 (https://github.com/revengopb/SnowyClient)',
                  }).timeout(const Duration(seconds: 20));
                  if (response.statusCode == 404) {
                    throw Exception('No Minecraft Java profile found for that username.');
                  }
                  if (response.statusCode != 200) {
                    throw Exception('Profile lookup failed (HTTP ' + response.statusCode.toString() + ').');
                  }
                  final profile = jsonDecode(response.body) as Map<String, dynamic>;
                  final uuid = profile['id'] as String?;
                  if (uuid == null || !RegExp(r'^[a-fA-F0-9]{32}
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 650;
    final items = tab == 0 ? skins : capes;
    final selectedItem = tab == 0 ? selectedSkin : selectedCape;
    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('CUSTOMIZE YOUR LOOK', style: TextStyle(
              color: ice, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Wardrobe', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Manage your Minecraft skins and capes in one place.',
              style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: panel, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF263A53))),
              child: Row(children: [
                Container(
                  width: compact ? 92 : 126, height: compact ? 124 : 158,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: [Color(0xFF183D5A), Color(0xFF111C2E)]),
                    borderRadius: BorderRadius.circular(15)),
                  child: Center(child: _PixelCharacter(cape: tab == 1 || selectedCape > 0)),
                ),
                const SizedBox(width: 18),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('PLAYER PREVIEW', style: TextStyle(
                    color: muted, fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(tab == 0 ? skins[selectedSkin] : capes[selectedCape],
                    style: TextStyle(fontSize: compact ? 16 : 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(tab == 0 ? 'Selected skin' : 'Selected cape',
                    style: const TextStyle(color: muted, fontSize: 11)),
                  const SizedBox(height: 13),
                  FilledButton.icon(
                    onPressed: () => _showNotice(context,
                      'Equipping will work after Minecraft account and cosmetics sync are connected.'),
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: const Text('Equip'),
                    style: FilledButton.styleFrom(
                      backgroundColor: ice, foregroundColor: const Color(0xFF07111E)),
                  ),
                ])),
              ]),
            ),
            const SizedBox(height: 20),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Skins'), icon: Icon(Icons.face_rounded)),
                ButtonSegment(value: 1, label: Text('Capes'), icon: Icon(Icons.dry_cleaning_rounded)),
              ],
              selected: {tab},
              onSelectionChanged: (value) => setState(() => tab = value.first),
              style: SegmentedButton.styleFrom(
                foregroundColor: muted, selectedForegroundColor: ice,
                selectedBackgroundColor: ice.withValues(alpha: 0.13)),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (var i = 0; i < items.length; i++)
                _WardrobeItem(
                  title: items[i],
                  icon: tab == 0 ? Icons.face_rounded : Icons.dry_cleaning_rounded,
                  selected: selectedItem == i,
                  onTap: () => setState(() {
                    if (tab == 0) {
                      selectedSkin = i;
                    } else {
                      selectedCape = i;
                    }
                  }),
                ),
            ]),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => _showNotice(context,
                tab == 0 ? 'Skin import will be added with file picker support.' :
                'Cape selection and account sync will be added in a future milestone.'),
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 0 ? 'Import skin' : 'Add cape'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ice, side: const BorderSide(color: Color(0xFF315879)),
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14)),
            ),
            const SizedBox(height: 14),
            const Text('Preview items are sample cosmetics. Account sync, skin upload and cape ownership checks are not connected yet.',
              style: TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}

).hasMatch(uuid)) {
                    throw const FormatException('Mojang returned an invalid profile ID.');
                  }
                  if (!mounted) return;
                  setState(() {
                    usernameSkinUuid = uuid;
                    usernameSkinName = profile['name'] as String? ?? username;
                    tab = 0;
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } catch (e) {
                  refreshDialog(() {
                    loading = false;
                    error = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: loading
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Find skin'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 650;
    final items = tab == 0 ? skins : capes;
    final selectedItem = tab == 0 ? selectedSkin : selectedCape;
    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 16 : 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('CUSTOMIZE YOUR LOOK', style: TextStyle(
              color: ice, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Wardrobe', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Manage your Minecraft skins and capes in one place.',
              style: TextStyle(color: muted, fontSize: 13)),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: panel, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF263A53))),
              child: Row(children: [
                Container(
                  width: compact ? 92 : 126, height: compact ? 124 : 158,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                      colors: [Color(0xFF183D5A), Color(0xFF111C2E)]),
                    borderRadius: BorderRadius.circular(15)),
                  child: Center(child: _PixelCharacter(cape: tab == 1 || selectedCape > 0)),
                ),
                const SizedBox(width: 18),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('PLAYER PREVIEW', style: TextStyle(
                    color: muted, fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(tab == 0 ? skins[selectedSkin] : capes[selectedCape],
                    style: TextStyle(fontSize: compact ? 16 : 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(tab == 0 ? 'Selected skin' : 'Selected cape',
                    style: const TextStyle(color: muted, fontSize: 11)),
                  const SizedBox(height: 13),
                  FilledButton.icon(
                    onPressed: () => _showNotice(context,
                      'Equipping will work after Minecraft account and cosmetics sync are connected.'),
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: const Text('Equip'),
                    style: FilledButton.styleFrom(
                      backgroundColor: ice, foregroundColor: const Color(0xFF07111E)),
                  ),
                ])),
              ]),
            ),
            const SizedBox(height: 20),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Skins'), icon: Icon(Icons.face_rounded)),
                ButtonSegment(value: 1, label: Text('Capes'), icon: Icon(Icons.dry_cleaning_rounded)),
              ],
              selected: {tab},
              onSelectionChanged: (value) => setState(() => tab = value.first),
              style: SegmentedButton.styleFrom(
                foregroundColor: muted, selectedForegroundColor: ice,
                selectedBackgroundColor: ice.withValues(alpha: 0.13)),
            ),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (var i = 0; i < items.length; i++)
                _WardrobeItem(
                  title: items[i],
                  icon: tab == 0 ? Icons.face_rounded : Icons.dry_cleaning_rounded,
                  selected: selectedItem == i,
                  onTap: () => setState(() {
                    if (tab == 0) {
                      selectedSkin = i;
                    } else {
                      selectedCape = i;
                    }
                  }),
                ),
            ]),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => _showNotice(context,
                tab == 0 ? 'Skin import will be added with file picker support.' :
                'Cape selection and account sync will be added in a future milestone.'),
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 0 ? 'Import skin' : 'Add cape'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ice, side: const BorderSide(color: Color(0xFF315879)),
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14)),
            ),
            const SizedBox(height: 14),
            const Text('Preview items are sample cosmetics. Account sync, skin upload and cape ownership checks are not connected yet.',
              style: TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}

class _WardrobeItem extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _WardrobeItem({
    required this.title, required this.icon, required this.selected, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 154,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? ice.withValues(alpha: 0.1) : panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? ice : const Color(0xFF263A53))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 72, width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFF1A2D43), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: selected ? ice : muted, size: 34),
          ),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(selected ? 'Selected' : 'Tap to preview',
            style: TextStyle(color: selected ? ice : muted, fontSize: 10)),
        ]),
      ),
    );
  }
}

class _PixelCharacter extends StatelessWidget {
  final bool cape;
  const _PixelCharacter({required this.cape});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66, height: 112,
      child: Stack(alignment: Alignment.topCenter, children: [
        if (cape)
          Positioned(top: 42, child: Container(
            width: 42, height: 59,
            decoration: BoxDecoration(
              color: const Color(0xFF338EC7),
              border: Border.all(color: const Color(0xFF8ADFFF), width: 2))),
        Positioned(top: 0, child: Container(
          width: 38, height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFE2B58D),
            border: Border.all(color: const Color(0xFF17263B), width: 2)),
          child: const Icon(Icons.face_6_rounded, color: Color(0xFF263A53), size: 28))),
        Positioned(top: 39, child: Container(
          width: 42, height: 43,
          decoration: BoxDecoration(
            color: const Color(0xFF69D8FF),
            border: Border.all(color: const Color(0xFF17263B), width: 2)))),
        Positioned(top: 82, left: 10, child: Container(
          width: 17, height: 27, color: const Color(0xFF334D6A))),
        Positioned(top: 82, right: 10, child: Container(
          width: 17, height: 27, color: const Color(0xFF334D6A))),
      ]),
    );
  }
}


class _ModrinthPack {
  final String id;
  final String title;
  final String description;
  final String author;
  final String? iconUrl;
  final int downloads;

  const _ModrinthPack({
    required this.id,
    required this.title,
    required this.description,
    required this.author,
    required this.iconUrl,
    required this.downloads,
  });

  factory _ModrinthPack.fromJson(Map<String, dynamic> json) => _ModrinthPack(
    id: json['project_id'] as String? ?? '',
    title: json['title'] as String? ?? 'Untitled modpack',
    description: json['description'] as String? ?? '',
    author: json['author'] as String? ?? 'Unknown author',
    iconUrl: json['icon_url'] as String?,
    downloads: json['downloads'] as int? ?? 0,
  );
}

class ModpacksScreen extends StatefulWidget {
  const ModpacksScreen({super.key});

  @override
  State<ModpacksScreen> createState() => _ModpacksScreenState();
}

class _ModpacksScreenState extends State<ModpacksScreen> {
  final TextEditingController searchController = TextEditingController();
  List<_ModrinthPack> results = [];
  List<String> downloaded = [];
  bool searching = false;
  String? error;
  String? downloadingId;

  @override
  void initState() {
    super.initState();
    _loadDownloaded();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  Future<Directory> _packsDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory('${support.path}${Platform.pathSeparator}modpacks');
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory;
  }

  Future<void> _loadDownloaded() async {
    try {
      final installed = await InstanceRepository().loadAll();
      if (!mounted) return;
      setState(() => downloaded = installed
          .where((item) => item.modpackProjectId != null)
          .map((item) => item.name)
          .toList());
    } catch (_) {
      // The installed list can be refreshed when storage becomes available.
    }
  }

  Future<void> _search() async {
    final query = searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        error = 'Enter a modpack name to search.';
        results = [];
      });
      return;
    }
    setState(() {
      searching = true;
      error = null;
      results = [];
    });
    try {
      final uri = Uri.https('api.modrinth.com', '/v2/search', {
        'query': query,
        'limit': '20',
        'facets': jsonEncode([['project_type:modpack']]),
      });
      final response = await http.get(uri, headers: {
        'User-Agent': 'SnowyClient/0.1.0 (https://github.com/revengopb/SnowyClient)',
      }).timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        throw Exception('Modrinth search returned HTTP ${response.statusCode}.');
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final hits = (body['hits'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(_ModrinthPack.fromJson)
          .where((pack) => pack.id.isNotEmpty)
          .toList();
      if (!mounted) return;
      setState(() => results = hits);
    } catch (e) {
      if (!mounted) return;
      setState(() => error = 'Could not search Modrinth. Check your internet and try again. ($e)');
    } finally {
      if (mounted) setState(() => searching = false);
    }
  }

  Future<void> _download(_ModrinthPack pack) async {
    setState(() {
      downloadingId = pack.id;
      error = null;
    });
    try {
      final versionsUri = Uri.https('api.modrinth.com', '/v2/project/${pack.id}/version');
      final versionsResponse = await http.get(versionsUri, headers: {
        'User-Agent': 'SnowyClient/0.1.0 (https://github.com/revengopb/SnowyClient)',
      }).timeout(const Duration(seconds: 25));
      if (versionsResponse.statusCode != 200) {
        throw Exception('Could not get modpack versions (HTTP ${versionsResponse.statusCode}).');
      }
      final versions = jsonDecode(versionsResponse.body) as List<dynamic>;
      Map<String, dynamic>? selectedFile;
      for (final version in versions.whereType<Map<String, dynamic>>()) {
        final files = (version['files'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>();
        for (final file in files) {
          final filename = file['filename'] as String? ?? '';
          if (filename.toLowerCase().endsWith('.mrpack') && file['url'] is String) {
            selectedFile = file;
            break;
          }
        }
        if (selectedFile != null) break;
      }
      if (selectedFile == null) {
        throw Exception('No downloadable .mrpack file was found for this project.');
      }
      final fileUri = Uri.parse(selectedFile['url'] as String);
      if (fileUri.scheme != 'https') {
        throw const FormatException('Modpack archive must be downloaded over HTTPS.');
      }
      final fileResponse = await http.get(fileUri).timeout(const Duration(minutes: 3));
      if (fileResponse.statusCode != 200) {
        throw Exception('Modpack download failed (HTTP ${fileResponse.statusCode}).');
      }
      final installer = ModpackInstaller();
      final result = await installer.installFromBytes(
        archiveBytes: fileResponse.bodyBytes,
        projectId: pack.id,
        projectName: pack.title,
      );
      installer.dispose();
      await _loadDownloaded();
      if (!mounted) return;
      _showNotice(context,
        'Installed ${pack.title}: ${result.downloadedFiles} client files verified and saved. Game launching is still being developed.');
    } catch (e) {
      if (!mounted) return;
      setState(() => error = 'Modpack install failed: $e');
    } finally {
      if (mounted) setState(() => downloadingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 650;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        title: const Text('Modrinth Modpacks', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(compact ? 16 : 28),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('SEARCH MODPACKS', style: TextStyle(
                color: ice, fontSize: 10, letterSpacing: 1.7, fontWeight: FontWeight.bold)),
              const SizedBox(height: 7),
              const Text('Find a pack by name', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Search Modrinth, download modpack files and create a local instance.',
                style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: TextField(
                  controller: searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    hintText: 'e.g. Better Minecraft',
                    filled: true, fillColor: panel,
                    prefixIcon: const Icon(Icons.search_rounded, color: muted),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(13),
                      borderSide: const BorderSide(color: Color(0xFF2A405A))),
                  ),
                )),
                const SizedBox(width: 9),
                FilledButton(
                  onPressed: searching ? null : _search,
                  style: FilledButton.styleFrom(
                    backgroundColor: ice, foregroundColor: const Color(0xFF07111E),
                    padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 17)),
                  child: searching
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Search'),
                ),
              ]),
              if (error != null) ...[
                const SizedBox(height: 14),
                Text(error!, style: const TextStyle(color: Color(0xFFFF9B9B), fontSize: 12)),
              ],
              const SizedBox(height: 22),
              Row(children: [
                const Text('Search results', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const Spacer(),
                Text('${results.length} packs', style: const TextStyle(color: muted, fontSize: 11)),
              ]),
              const SizedBox(height: 12),
              if (results.isEmpty && !searching)
                Container(
                  width: double.infinity, padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)),
                  child: const Text('Search for a modpack to see results here.',
                    style: TextStyle(color: muted, fontSize: 12)),
                ),
              for (final pack in results) ...[
                _ModrinthPackTile(
                  pack: pack,
                  downloading: downloadingId == pack.id,
                  onDownload: () => _download(pack),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 22),
              const Text('Downloaded modpacks', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              if (downloaded.isEmpty)
                const Text('No modpacks downloaded yet.', style: TextStyle(color: muted, fontSize: 12)),
              for (final name in downloaded)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.inventory_2_rounded, color: ice),
                  title: Text(name, style: const TextStyle(fontSize: 12)),
                  subtitle: const Text('Installed locally • launching not ready yet',
                    style: TextStyle(color: muted, fontSize: 10)),
                ),
              const SizedBox(height: 18),
              const Text('Modpack files are installed and hash-checked. Minecraft libraries, assets, loader setup and game launching are still pending.',
                style: TextStyle(color: muted, fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ModrinthPackTile extends StatelessWidget {
  final _ModrinthPack pack;
  final bool downloading;
  final VoidCallback onDownload;

  const _ModrinthPackTile({
    required this.pack, required this.downloading, required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: panel, borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFF263A53))),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: pack.iconUrl == null
              ? Container(width: 52, height: 52, color: panelSoft,
                  child: const Icon(Icons.inventory_2_rounded, color: ice))
              : Image.network(pack.iconUrl!, width: 52, height: 52, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(width: 52, height: 52,
                    color: panelSoft, child: const Icon(Icons.inventory_2_rounded, color: ice))),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(pack.title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(pack.description, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: muted, fontSize: 10)),
          const SizedBox(height: 5),
          Text('by ${pack.author} • ${pack.downloads} downloads',
            style: const TextStyle(color: muted, fontSize: 9)),
        ])),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Download modpack',
          onPressed: downloading ? null : onDownload,
          icon: downloading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: ice))
              : const Icon(Icons.download_rounded, color: ice),
        ),
      ]),
    );
  }
}
