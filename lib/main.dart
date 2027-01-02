import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'core/models/launcher_instance.dart';
import 'core/services/modpack_installer.dart';
import 'core/services/minecraft_launch_service.dart';
import 'core/storage/instance_repository.dart';

final ValueNotifier<Color> snowyAccent = ValueNotifier<Color>(const Color(0xFF69D8FF));
final ValueNotifier<String> snowyThemeName = ValueNotifier<String>('Midnight Ice');


enum LauncherAccountType { microsoft, offline }

class LauncherAccountSession {
  final LauncherAccountType type;
  final String playerName;
  /// Optional full-body skin preview image supplied by the account/skin service.
  final String? skinPreviewUrl;
  /// Offline accounts may choose Steve or Alex.
  final String offlineSkinName;
  final String uuid;
  final String accessToken;
  final String userType;
  const LauncherAccountSession({
    required this.type,
    required this.playerName,
    this.skinPreviewUrl,
    this.offlineSkinName = 'Steve',
    this.uuid = '',
    this.accessToken = '0',
    this.userType = 'legacy',
  });
}

/// Null until the player signs in. Auth flows should update this notifier.
final ValueNotifier<LauncherAccountSession?> activeLauncherAccount =
    ValueNotifier<LauncherAccountSession?>(null);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    await SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  runApp(const FlashLauncherApp());
}

const Color bg = Color(0xFF080E1B);
const Color panel = Color(0xFF111C2E);
const Color panelSoft = Color(0xFF17263B);
const Color ice = Color(0xFF69D8FF);
const Color muted = Color(0xFF91A4BB);

class FlashLauncherApp extends StatelessWidget {
  const FlashLauncherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: snowyAccent,
      builder: (context, accent, _) => MaterialApp(
      title: 'FlashLauncher',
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

  Future<void> _launchDefaultInstance() async {
    var account = activeLauncherAccount.value;
    if (account == null) {
      await _showAddAccountDialog(context);
      account = activeLauncherAccount.value;
    }
    if (account == null) return;
    if (account.uuid.isEmpty || account.accessToken.isEmpty) {
      _showNotice(context, 'This account is missing its launch credentials.');
      return;
    }
    try {
      final instances = await InstanceRepository().loadAll();
      if (instances.isEmpty) {
        setState(() => selected = 1);
        _showNotice(context, 'Create a Minecraft instance first.');
        return;
      }
      final instance = instances.first;
      if (instance.loader.toLowerCase() != 'vanilla') {
        _showNotice(context, 'The Android launch engine currently supports Vanilla only.');
        setState(() => selected = 1);
        return;
      }
      _showNotice(context, 'Starting ' + instance.name + '…');
      final support = await getApplicationSupportDirectory();
      final gameDirectory = Directory(
        support.path + Platform.pathSeparator + 'flashlauncher' +
        Platform.pathSeparator + 'game',
      );
      final service = MinecraftLaunchService();
      try {
        await service.launch(
          instance: instance,
          gameDirectory: gameDirectory,
          username: account.playerName,
          uuid: account.uuid,
          accessToken: account.accessToken,
          userType: account.userType,
        );
      } finally {
        service.dispose();
      }
    } catch (error) {
      _showNotice(context, 'Could not launch Minecraft: ' + error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 720;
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
                          ? HomeScreen(key: const ValueKey('home'), onInstances: () => setState(() => selected = 1), onMods: () => setState(() => selected = 2), onWardrobe: () => setState(() => selected = 3), onSettings: () => setState(() => selected = 7), onPlay: _launchDefaultInstance)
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
      width: 184,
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
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('FLASHLAUNCHER', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 0.6)),
                Text('MINECRAFT LAUNCHER', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(
                  fontSize: 8, color: muted, letterSpacing: 0.7)),
              ])),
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
                          Expanded(child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(
                            color: active ? Colors.white : muted,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500))),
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
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: Color(0xFF17263A))),
      ),
      child: Row(children: [
        const Text('FLASH / ', style: TextStyle(color: muted, fontSize: 12)),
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
  final VoidCallback onInstances;
  final VoidCallback onMods;
  final VoidCallback onWardrobe;
  final VoidCallback onSettings;
  final VoidCallback onPlay;

  const HomeScreen({
    super.key,
    required this.onInstances,
    required this.onMods,
    required this.onWardrobe,
    required this.onSettings,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 850;
    return Container(
      color: const Color(0xFF080B11),
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF101A28), Color(0xFF090D14), Color(0xFF07090E)],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(wide ? 18 : 10, 10, wide ? 18 : 10, 0),
                  child: _LobbyTopStrip(),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(wide ? 18 : 12),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 7,
                                child: _buildMainColumn(context, wide: true),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 3,
                                child: _buildSideColumn(context),
                              ),
                            ],
                          )
                        : _buildMainColumn(context, wide: false),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMainColumn(BuildContext context, {required bool wide}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LobbySectionLabel(
          eyebrow: 'FLASHLAUNCHER  /  HOME',
          title: 'Your game, ready.',
          subtitle: 'Choose a profile and launch Minecraft Java Edition.',
        ),
        const SizedBox(height: 16),
        Container(
          padding: EdgeInsets.all(wide ? 26 : 20),
          decoration: BoxDecoration(
            color: const Color(0xFF101722),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF26384B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF15364A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.videogame_asset_rounded, color: Color(0xFF7DDCFF), size: 21),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('MINECRAFT JAVA EDITION',
                          style: TextStyle(color: Color(0xFF8FA7BD), fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.w800)),
                        SizedBox(height: 4),
                        Text('Launch center',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF132A25),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0xFF285746)),
                    ),
                    child: const Text('JAVA',
                      style: TextStyle(color: Color(0xFF83D6B2), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(color: Color(0xFF253140), height: 1),
              const SizedBox(height: 19),
              const Text('SELECTED PROFILE',
                style: TextStyle(color: Color(0xFF8FA7BD), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Minecraft instance',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        SizedBox(height: 4),
                        Text('Select or manage your game version in Profiles.',
                          style: TextStyle(color: Color(0xFF8D9AAA), fontSize: 11)),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: onInstances,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFBCEBFF),
                      side: const BorderSide(color: Color(0xFF35536B)),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                    ),
                    child: const Text('MANAGE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.7)),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: wide ? 220 : double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: onPlay,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF67D5F5),
                    foregroundColor: const Color(0xFF06121B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 23),
                  label: const Text('PLAY MINECRAFT',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _LobbySectionLabel(
          eyebrow: 'LIBRARY',
          title: 'Quick access',
          subtitle: 'Manage your launcher content and preferences.',
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: wide ? 2 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 9,
          crossAxisSpacing: 9,
          childAspectRatio: wide ? 2.9 : 2.35,
          children: [
            _LobbyDestination(icon: Icons.layers_outlined, title: 'Profiles', subtitle: 'Versions & instances', onTap: onInstances),
            _LobbyDestination(icon: Icons.explore_outlined, title: 'Explore', subtitle: 'Mods & modpacks', onTap: onMods),
            _LobbyDestination(icon: Icons.checkroom_outlined, title: 'Wardrobe', subtitle: 'Skins & capes', onTap: onWardrobe),
            _LobbyDestination(icon: Icons.tune_rounded, title: 'Settings', subtitle: 'Launcher preferences', onTap: onSettings),
          ],
        ),
      ],
    );
  }

  Widget _buildSideColumn(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF101722),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF26384B)),
          ),
          child: ValueListenableBuilder<LauncherAccountSession?>(
            valueListenable: activeLauncherAccount,
            builder: (context, account, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('PLAYER ACCOUNT',
                    style: TextStyle(color: Color(0xFF8FA7BD), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1B3042),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF35536B)),
                        ),
                        child: const Icon(Icons.person_outline_rounded, color: Color(0xFFBCEBFF), size: 25),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(account?.playerName ?? 'No account connected',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(account == null ? 'Sign in to continue' :
                              (account.type == LauncherAccountType.microsoft ? 'Microsoft account' : 'Offline account'),
                              style: const TextStyle(color: Color(0xFF8D9AAA), fontSize: 10)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _showAddAccountDialog(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFBCEBFF),
                        side: const BorderSide(color: Color(0xFF35536B)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: Icon(account == null ? Icons.add_rounded : Icons.manage_accounts_outlined, size: 17),
                      label: Text(account == null ? 'ADD ACCOUNT' : 'MANAGE ACCOUNT',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF101722),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF26384B)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('FLASHLAUNCHER',
                style: TextStyle(color: Color(0xFF8FA7BD), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              SizedBox(height: 10),
              Text('A focused home for your Minecraft Java setup.',
                style: TextStyle(color: Colors.white, fontSize: 13, height: 1.45, fontWeight: FontWeight.w600)),
              SizedBox(height: 8),
              Text('Your profiles, content and launcher settings stay one tap away.',
                style: TextStyle(color: Color(0xFF8D9AAA), fontSize: 10, height: 1.5)),
            ],
          ),
        ),
      ],
    );
  }
}

class _LobbySectionLabel extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String subtitle;
  const _LobbySectionLabel({required this.eyebrow, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(eyebrow, style: const TextStyle(color: Color(0xFF70CFF0), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
      const SizedBox(height: 5),
      Text(title, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(color: Color(0xFF8D9AAA), fontSize: 11)),
    ],
  );
}

class _LobbyDestination extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _LobbyDestination({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFF101722),
    borderRadius: BorderRadius.circular(9),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: const Color(0xFF26384B)),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF80D9F7), size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF8D9AAA), fontSize: 9)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF71869A), size: 12),
          ],
        ),
      ),
    ),
  );
}

class _LobbyTopStrip extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: const Color(0xFF101116),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: const Color(0xFF30323A)),
    ),
    child: Row(children: [
      const _SnowMark(),
      const SizedBox(width: 10),
      const Text('FLASHLAUNCHER', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 0.8)),
      const Spacer(),
      const Icon(Icons.notifications_none_rounded, color: muted, size: 19),
      const SizedBox(width: 13),
      ValueListenableBuilder<LauncherAccountSession?>(
        valueListenable: activeLauncherAccount,
        builder: (context, account, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          const CircleAvatar(radius: 12, backgroundColor: Color(0xFF29394B),
            child: Icon(Icons.person, size: 15, color: Colors.white)),
          const SizedBox(width: 7),
          Text(account?.playerName ?? 'Add Account',
            style: const TextStyle(fontSize: 11, color: Colors.white)),
          const SizedBox(width: 8),
          const Icon(Icons.keyboard_arrow_down_rounded, color: muted, size: 18),
        ]),
      ),
    ]),
  );
}

class _WoodRoomBackdrop extends StatelessWidget {
  const _WoodRoomBackdrop();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _WoodRoomPainter(),
    child: const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0xFF332318), Color(0xFF19130F), Color(0xFF090909)],
        ),
      ),
    ),
  );
}

class _WoodRoomPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wood = Paint()..color = const Color(0xFF6A4024).withValues(alpha: 0.34);
    final dark = Paint()..color = const Color(0xFF080706).withValues(alpha: 0.38);
    for (var i = 0; i < 13; i++) {
      final y = size.height * i / 13;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 8), dark);
      canvas.drawRect(Rect.fromLTWH(0, y + 9, size.width, 3), wood);
    }
    for (var i = 0; i < 8; i++) {
      final x = size.width * i / 8;
      canvas.drawRect(Rect.fromLTWH(x, 0, 10, size.height * 0.25), dark);
    }
    final lantern = Paint()..color = const Color(0xFFFFB65C).withValues(alpha: 0.48);
    canvas.drawCircle(Offset(size.width * 0.28, size.height * 0.18), 18, lantern);
    canvas.drawCircle(Offset(size.width * 0.72, size.height * 0.18), 18, lantern);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LobbyAccountSlot extends StatelessWidget {
  final VoidCallback onTap;
  const _LobbyAccountSlot({required this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 104,
    child: Column(children: [
      const Text('ADD ACCOUNT', style: TextStyle(
        color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700,
        shadows: [Shadow(color: Colors.black, blurRadius: 6)])),
      const SizedBox(height: 9),
      Container(
        height: 112, width: 88,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          borderRadius: BorderRadius.circular(7),
        ),
        child: const Center(child: _PixelCharacter(cape: false)),
      ),
      const SizedBox(height: 7),
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(30),
        child: const CircleAvatar(radius: 15, backgroundColor: Color(0xCC11151D),
          child: Icon(Icons.add_rounded, color: Colors.white, size: 20)),
      ),
    ]),
  );
}

class _LobbyRightRail extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ValueListenableBuilder<LauncherAccountSession?>(
        valueListenable: activeLauncherAccount,
        builder: (context, account, _) {
          if (account?.type != LauncherAccountType.microsoft) {
            return const SizedBox.shrink();
          }
          return Column(children: [
            _railSection('FRIENDS', [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF11141B),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: const Color(0xFF2A2D35)),
                ),
                child: const Column(children: [
                  Icon(Icons.people_outline_rounded, color: muted, size: 22),
                  SizedBox(height: 7),
                  Text('No friends to show yet', style: TextStyle(
                    color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  SizedBox(height: 3),
                  Text('Your Microsoft friends list will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 8)),
                ]),
              ),
            ]),
            const SizedBox(height: 9),
            _railSection('CHAT', [
              InkWell(
                onTap: () => _showNotice(context,
                  'Microsoft friend chat will be available after Microsoft account and friends integration.'),
                borderRadius: BorderRadius.circular(7),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                  child: Row(children: [
                    Icon(Icons.chat_bubble_outline_rounded, color: ice, size: 18),
                    SizedBox(width: 9),
                    Expanded(child: Text('Open messages', style: TextStyle(fontSize: 10))),
                    Icon(Icons.chevron_right_rounded, color: muted, size: 17),
                  ]),
                ),
              ),
            ]),
          ]);
        },
      ),
      const SizedBox(height: 9),
      _railSection('SERVERS', [
        _ServerRow(name: 'Community SMP', online: '223 online'),
        _ServerRow(name: 'Frost PvP', online: '3 online'),
        _ServerRow(name: 'Survival', online: '40 online'),
      ]),
      const SizedBox(height: 9),
      Expanded(child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(11),
        decoration: _railDecoration(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('LATEST NEWS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Expanded(child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: const LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(0xFF294D63), Color(0xFF101923), Color(0xFF070A0E)],
              ),
            ),
            child: const Center(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.ac_unit_rounded, color: ice, size: 30),
                SizedBox(height: 8),
                Text('FLASHLAUNCHER', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                Text('Updates coming soon', style: TextStyle(color: muted, fontSize: 10)),
              ],
            )),
          )),
        ]),
      )),
    ],
  );

  Widget _railSection(String title, List<Widget> children) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(11),
    decoration: _railDecoration(),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      ...children,
    ]),
  );

  BoxDecoration _railDecoration() => BoxDecoration(
    color: const Color(0xD90B0D12),
    borderRadius: BorderRadius.circular(10),
    border: Border.all(color: const Color(0xFF30323A)),
  );
}

class _FriendRow extends StatelessWidget {
  final String name;
  final String status;
  const _FriendRow({required this.name, required this.status});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: const Color(0xFF11141B),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: const Color(0xFF2A2D35)),
    ),
    child: Row(children: [
      const CircleAvatar(radius: 13, backgroundColor: Color(0xFF536B52),
        child: Icon(Icons.person, size: 15, color: Colors.white)),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        Text(status, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: muted, fontSize: 8)),
      ])),
      const Icon(Icons.chat_bubble_outline_rounded, color: muted, size: 15),
    ]),
  );
}

class _ServerRow extends StatelessWidget {
  final String name;
  final String online;
  const _ServerRow({required this.name, required this.online});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
    decoration: BoxDecoration(
      color: const Color(0xFF11141B),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: const Color(0xFF2A2D35)),
    ),
    child: Row(children: [
      const Icon(Icons.dns_rounded, color: Color(0xFF8CCB76), size: 20),
      const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(name, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
        Text(online, style: const TextStyle(color: muted, fontSize: 8)),
      ])),
      const Icon(Icons.play_arrow_rounded, color: Colors.white70, size: 17),
    ]),
  );
}

class _LobbyQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _LobbyQuickAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      foregroundColor: ice,
      side: const BorderSide(color: Color(0xFF303B49)),
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 5),
      backgroundColor: const Color(0xFF10141B),
    ),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 17),
      const SizedBox(height: 4),
      Text(label, style: const TextStyle(fontSize: 8, fontWeight: FontWeight.bold)),
    ]),
  );
}

class _SnowfallBackdrop extends StatelessWidget {
  const _SnowfallBackdrop();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _SnowfallPainter()),
  );
}

class _SnowfallPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFBDEBFF).withValues(alpha: 0.22);
    for (var i = 0; i < 72; i++) {
      final x = ((i * 83) % 997) / 997 * size.width;
      final y = ((i * 137) % 991) / 991 * size.height;
      final radius = i % 5 == 0 ? 2.0 : 1.0;
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LobbyPlayPanel extends StatelessWidget {
  final VoidCallback onPlay;
  final bool compact;
  const _LobbyPlayPanel({required this.onPlay, required this.compact});

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: compact ? 230 : 360),
    padding: EdgeInsets.all(compact ? 22 : 30),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFF3A789B)),
      gradient: const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xCC174A6B), Color(0xDD102943), Color(0xEE0B1728)],
      ),
      boxShadow: [BoxShadow(color: ice.withValues(alpha: 0.08), blurRadius: 32, spreadRadius: 2)],
    ),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(Icons.ac_unit_rounded, color: ice.withValues(alpha: 0.8), size: compact ? 38 : 54),
      const SizedBox(height: 12),
      Text('WELCOME TO', style: TextStyle(
        color: const Color(0xFFB5D9ED), fontSize: 9, letterSpacing: 3, fontWeight: FontWeight.bold)),
      const SizedBox(height: 5),
      Text('SNOWY WORLD', textAlign: TextAlign.center, style: TextStyle(
        fontSize: compact ? 25 : 34, letterSpacing: 1.4, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      const Text('Your next adventure starts here.', style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 24),
      SizedBox(
        width: compact ? double.infinity : 230,
        height: 58,
        child: FilledButton(
          onPressed: onPlay,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF75DFFF),
            foregroundColor: const Color(0xFF071321),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            elevation: 8,
          ),
          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.play_arrow_rounded, size: 26),
            SizedBox(width: 8),
            Text('PLAY', style: TextStyle(fontSize: 17, letterSpacing: 2, fontWeight: FontWeight.w900)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      const Text('JAVA EDITION  •  GUEST PROFILE', style: TextStyle(
        color: Color(0xFF8DAAC0), fontSize: 9, letterSpacing: 1.1)),
    ]),
  );
}

class _LobbyModeList extends StatelessWidget {
  final bool compact;
  const _LobbyModeList({required this.compact});

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.person_rounded, 'SINGLEPLAYER', 'Your worlds'),
      (Icons.public_rounded, 'MULTIPLAYER', 'Play with friends'),
      (Icons.castle_rounded, 'REALMS', 'Minecraft Realms'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 12, left: 3),
        child: Text('GAME MODES', style: TextStyle(
          color: ice, fontSize: 9, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
      ),
      for (final item in items)
        Container(
          margin: const EdgeInsets.only(bottom: 9),
          decoration: BoxDecoration(
            color: const Color(0xB9112032),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: const Color(0xFF29445E)),
          ),
          child: ListTile(
            dense: compact,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            leading: Icon(item.$1, color: ice, size: 20),
            title: Text(item.$2, style: const TextStyle(
              fontSize: 10, letterSpacing: 0.5, fontWeight: FontWeight.bold)),
            subtitle: Text(item.$3, style: const TextStyle(color: muted, fontSize: 9)),
            onTap: () => _showNotice(context, item.$2 == 'SINGLEPLAYER'
              ? 'Press PLAY to open your installed instances.'
              : '${item.$2} is not connected yet.'),
          ),
        ),
    ]);
  }
}

class _LobbyProfileCard extends StatelessWidget {
  final bool compact;
  const _LobbyProfileCard({required this.compact});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: const Color(0xB9112032),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF29445E)),
    ),
    child: Column(children: [
      const Text('PLAYER', style: TextStyle(
        color: ice, fontSize: 9, letterSpacing: 1.8, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      Container(
        width: compact ? 78 : 104,
        height: compact ? 100 : 132,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          gradient: const LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0xFF234B68), Color(0xFF102237)]),
        ),
        child: Center(child: _PixelCharacter(cape: true)),
      ),
      const SizedBox(height: 10),
      const Text('Player', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      const SizedBox(height: 3),
      const Text('Guest account', style: TextStyle(color: muted, fontSize: 9)),
      const SizedBox(height: 9),
      OutlinedButton(
        onPressed: () => _showNotice(context, 'Microsoft account sign-in will be connected in a later milestone.'),
        style: OutlinedButton.styleFrom(
          foregroundColor: ice, side: const BorderSide(color: Color(0xFF3A789B)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
        child: const Text('PROFILE', style: TextStyle(fontSize: 9, letterSpacing: 1)),
      ),
    ]),
  );
}

class _LobbyBottomButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _LobbyBottomButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 16),
    label: Text(label, style: const TextStyle(fontSize: 9, letterSpacing: 1, fontWeight: FontWeight.bold)),
    style: OutlinedButton.styleFrom(
      foregroundColor: const Color(0xFFB8DDF1),
      side: const BorderSide(color: Color(0xFF29445E)),
      backgroundColor: const Color(0x99101D2D),
      padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
    ),
  );
}

class _LobbyActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;
  const _LobbyActionCard({
    required this.icon, required this.title, required this.subtitle,
    required this.onTap, this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: primary ? const Color(0xFF153B58) : panel,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: primary ? const Color(0xFF4B9AC3) : const Color(0xFF263A53))),
          child: Row(children: [
            Container(width: 42, height: 42,
              decoration: BoxDecoration(color: ice.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: ice, size: 22)),
            const SizedBox(width: 12),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: muted, fontSize: 10),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              ])),
            const Icon(Icons.chevron_right_rounded, color: muted),
          ]),
        ),
      ),
    );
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
          Text('FlashLauncher is getting ready for its first release.',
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
            const Text('Choose an accent palette for your FlashLauncher interface.',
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
                    Text('FlashLauncher', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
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



String _offlineUuid(String playerName) {
  final bytes = md5.convert(utf8.encode('OfflinePlayer:$playerName')).bytes.toList();
  bytes[6] = (bytes[6] & 0x0f) | 0x30;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

Future<void> _showAddAccountDialog(BuildContext context) async {
  final nameController = TextEditingController();
  var selectedSkin = 'Steve';
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Add account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Offline account', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            TextField(
              controller: nameController,
              maxLength: 16,
              decoration: const InputDecoration(
                labelText: 'Minecraft username',
                hintText: 'Player123',
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: selectedSkin,
              decoration: const InputDecoration(labelText: 'Default skin'),
              items: const ['Steve', 'Alex']
                  .map((skin) => DropdownMenuItem(value: skin, child: Text(skin)))
                  .toList(),
              onChanged: (value) => setDialogState(() => selectedSkin = value ?? 'Steve'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Offline mode only works on servers that allow offline accounts.',
              style: TextStyle(color: muted, fontSize: 11),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _showNotice(
              dialogContext,
              'Microsoft sign-in is not connected yet. Only offline profiles can be added now.',
            ),
            child: const Text('Microsoft'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final playerName = nameController.text.trim();
              final validCharacters = RegExp(r'^[A-Za-z0-9_]+').hasMatch(playerName) &&
                  !RegExp(r'[^A-Za-z0-9_]').hasMatch(playerName);
              if (playerName.length < 3 || playerName.length > 16 || !validCharacters) {
                _showNotice(dialogContext, 'Use 3–16 letters, numbers, or underscores.');
                return;
              }
              activeLauncherAccount.value = LauncherAccountSession(
                type: LauncherAccountType.offline,
                playerName: playerName,
                offlineSkinName: selectedSkin,
                uuid: _offlineUuid(playerName),
                accessToken: '0',
                userType: 'legacy',
              );
              Navigator.pop(dialogContext);
            },
            child: const Text('Add offline account'),
          ),
        ],
      ),
    ),
  );
  nameController.dispose();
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
  bool launching = false;
  String launchStatus = '';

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


  Future<void> _launchInstance(LauncherInstance instance) async {
    final account = activeLauncherAccount.value;
    if (account == null) {
      await _showAddAccountDialog(context);
      return;
    }
    if (account.uuid.isEmpty || account.accessToken.isEmpty) {
      _showNotice(context, 'This account is missing its launch credentials.');
      return;
    }
    if (instance.loader.toLowerCase() != 'vanilla') {
      _showNotice(context, 'Only Vanilla profiles are connected to the launch engine in this step.');
      return;
    }

    setState(() {
      launching = true;
      launchStatus = 'Preparing ' + instance.name + '…';
    });
    final service = MinecraftLaunchService();
    try {
      final supportDirectory = await getApplicationSupportDirectory();
      final gameDirectory = Directory(
        supportDirectory.path + Platform.pathSeparator +
        'flashlauncher' + Platform.pathSeparator + 'game',
      );
      await service.launch(
        instance: instance,
        gameDirectory: gameDirectory,
        username: account.playerName,
        uuid: account.uuid,
        accessToken: account.accessToken,
        userType: account.userType,
        onProgress: (completed, total, step) {
          if (!mounted) return;
          setState(() => launchStatus = step);
        },
        onDownloadProgress: (completed, total, file) {
          if (!mounted) return;
          setState(() => launchStatus = 'Downloading ' + file +
              ' (' + completed.toString() + '/' + total.toString() + ')');
        },
      );
      if (mounted && !Platform.isAndroid) _showNotice(context, 'Minecraft closed successfully.');
    } catch (error) {
      if (mounted) _showNotice(context, 'Could not launch Minecraft: ' + error.toString());
    } finally {
      service.dispose();
      if (mounted) {
        setState(() {
          launching = false;
          launchStatus = '';
        });
      }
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
              if (launching) ...[
                Row(children: [
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      launchStatus,
                      style: const TextStyle(color: ice, fontSize: 12),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
              ],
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
                    onLaunch: () => _launchInstance(instance),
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
  String? _skinPath;
  String? _capePath;
  String _skinName = 'Imported skin';
  String _capeName = 'Imported cape';

  List<String> get skins => ['Steve', 'Alex', if (_skinPath != null) _skinName];
  List<String> get capes => ['No cape', if (_capePath != null) _capeName];

  Future<void> _importCosmetic() async {
    final isSkin = tab == 0;
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final item = picked.files.single;
      final bytes = item.bytes ??
          (item.path == null ? null : await File(item.path!).readAsBytes());
      if (bytes == null || bytes.isEmpty) {
        throw Exception('Could not read the selected PNG file.');
      }

      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();
      codec.dispose();

      final valid = isSkin
          ? ((width == 64 && height == 64) || (width == 64 && height == 32))
          : (width == 64 && height == 32);
      if (!valid) {
        throw Exception(isSkin
            ? 'Skin PNG must be 64×64 or legacy 64×32.'
            : 'Cape PNG must be 64×32.');
      }

      final support = await getApplicationSupportDirectory();
      final folder = Directory(
        '${support.path}${Platform.pathSeparator}flashlauncher${Platform.pathSeparator}cosmetics',
      );
      await folder.create(recursive: true);
      final safeName = (item.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_'));
      final destination = File(
        '${folder.path}${Platform.pathSeparator}${isSkin ? 'skin_' : 'cape_'}$safeName',
      );
      await destination.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      setState(() {
        if (isSkin) {
          _skinPath = destination.path;
          _skinName = item.name;
          selectedSkin = 2;
        } else {
          _capePath = destination.path;
          _capeName = item.name;
          selectedCape = 1;
        }
      });
      _showNotice(context, isSkin ? 'Skin imported and saved locally.' : 'Cape imported and saved locally.');
    } catch (error) {
      if (!mounted) return;
      _showNotice(context, 'Import failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 650;
    final items = tab == 0 ? skins : capes;
    final selected = tab == 0 ? selectedSkin : selectedCape;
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
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF263A53))),
              child: Row(children: [
                SizedBox(width: compact ? 92 : 126, height: compact ? 124 : 158,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF183D5A), Color(0xFF111C2E)]),
                      borderRadius: BorderRadius.circular(15)),
                    child: Center(
                    child: tab == 0 && selectedSkin >= 2 && _skinPath != null
                        ? Image.file(File(_skinPath!), fit: BoxFit.contain)
                        : tab == 1 && selectedCape >= 1 && _capePath != null
                            ? Image.file(File(_capePath!), fit: BoxFit.contain)
                            : _PixelCharacter(cape: tab == 1 || selectedCape > 0),
                  ))),
                const SizedBox(width: 18),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('PLAYER PREVIEW', style: TextStyle(
                    color: muted, fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(items[selected], style: TextStyle(
                    fontSize: compact ? 16 : 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Text(tab == 0 ? 'Selected skin' : 'Selected cape',
                    style: const TextStyle(color: muted, fontSize: 11)),
                  const SizedBox(height: 13),
                  FilledButton.icon(
                    onPressed: () => _showNotice(context,
                      'Equipping will work after Minecraft account and cosmetics sync are connected.'),
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: const Text('Equip'),
                    style: FilledButton.styleFrom(backgroundColor: ice,
                      foregroundColor: const Color(0xFF07111E))),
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
              style: SegmentedButton.styleFrom(foregroundColor: muted,
                selectedForegroundColor: ice, selectedBackgroundColor: ice.withValues(alpha: 0.13))),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 12, children: [
              for (var i = 0; i < items.length; i++)
                _WardrobeItem(
                  title: items[i],
                  imagePath: tab == 0 && i == 2 ? _skinPath : (tab == 1 && i == 1 ? _capePath : null),
                  icon: tab == 0 ? Icons.face_rounded : Icons.dry_cleaning_rounded,
                  selected: selected == i,
                  onTap: () => setState(() {
                    if (tab == 0) { selectedSkin = i; } else { selectedCape = i; }
                  }),
                ),
            ]),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _importCosmetic,
              icon: const Icon(Icons.add_rounded),
              label: Text(tab == 0 ? 'Import skin PNG' : 'Import cape PNG'),
              style: OutlinedButton.styleFrom(foregroundColor: ice,
                side: const BorderSide(color: Color(0xFF315879)),
                padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 14))),
            const SizedBox(height: 14),
            const Text('Choose Steve/Alex or import PNG cosmetics. Imported files are saved on this device; applying them inside Minecraft still needs runtime integration.',
              style: TextStyle(color: muted, fontSize: 11)),
          ]),
        ),
      ),
    );
  }
}

class _WardrobeItem extends StatelessWidget {
  final String title;
  final String? imagePath;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _WardrobeItem({
    required this.title, this.imagePath, required this.icon, required this.selected, required this.onTap,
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
            child: imagePath != null
                ? Image.file(File(imagePath!), fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(icon, color: selected ? ice : muted, size: 34))
                : Icon(icon, color: selected ? ice : muted, size: 34),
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
              border: Border.all(color: const Color(0xFF8ADFFF), width: 2)))),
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
        'User-Agent': 'FlashLauncher/0.1.0 (https://github.com/revengopb/FlashLauncher)',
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
        'User-Agent': 'FlashLauncher/0.1.0 (https://github.com/revengopb/FlashLauncher)',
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
