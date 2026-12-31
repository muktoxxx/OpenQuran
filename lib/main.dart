import 'package:flutter/material.dart';

import 'api.dart';
import 'backup.dart';
import 'bookmarks_ui.dart';
import 'backend.dart';
import 'drive_backup.dart';
import 'explore.dart';
import 'home.dart';
import 'mushaf.dart';
import 'notifications.dart';
import 'omni_queue.dart';
import 'sia_backup.dart';
import 'read.dart';
import 'settings.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  // One-way Omni queue (offline-first): regular reading records into
  // the local queue; free reading never emits activity. Sync is
  // attempted on start only when the user configured a server+token.
  try {
    await OmniService.instance.load();
    store.activityListener = OmniService.instance.record;
    if (OmniService.instance.settings.isConfigured &&
        OmniService.instance.queue.pending.isNotEmpty) {
      // Fire-and-forget: offline simply keeps the queue.
      OmniService.instance.syncNow(appVersion: kAppVersion);
    }
  } catch (_) {
    // Omni integration must never block reading.
  }
  try {
    await SiaBackupStore.instance.load();
  } catch (_) {
    // Encrypted-backup settings are optional.
  }
  // Optional online sync + Drive backup. Both are no-ops when not
  // configured / not connected; local-first use never depends on them.
  try {
    await BackendService.instance.init();
  } catch (_) {
    // A misconfigured backend must never block reading.
  }
  try {
    await DriveBackupService.instance.init();
    // On-change auto-backup: debounced inside the service, and a
    // no-op unless the user connected Drive and chose that mode.
    store.addListener(
      () => DriveBackupService.instance.onStoreChanged(store),
    );
    await DriveBackupService.instance.maybeAutoBackup(store);
  } catch (_) {
    // Drive is optional; local backup files still work.
  }
  await ReminderService.instance.init();
  if (store.remindersEnabled) {
    await ReminderService.instance.scheduleDaily(store.reminderTime);
  }
  runApp(OpenQuranApp(store: store));
}

class OpenQuranApp extends StatelessWidget {
  OpenQuranApp({super.key, required this.store}) : api = QuranApi();

  final AppStore store;
  final QuranApi api;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        return MaterialApp(
          title: 'OpenQuran Habit',
          debugShowCheckedModeBanner: false,
          theme: oqTheme(Brightness.light),
          darkTheme: oqTheme(Brightness.dark),
          themeMode: store.darkTheme ? ThemeMode.dark : ThemeMode.light,
          home: store.onboarded
              ? AppShell(store: store, api: api)
              : OnboardingScreen(store: store),
        );
      },
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _goal = 10;
  TimeOfDay _reminder = const TimeOfDay(hour: 7, minute: 0);
  bool _accepted = false;

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminder,
    );
    if (picked != null) setState(() => _reminder = picked);
  }

  Future<void> _start() async {
    final hhmm =
        '${_reminder.hour.toString().padLeft(2, '0')}:${_reminder.minute.toString().padLeft(2, '0')}';
    widget.store.completeOnboarding(goalVerses: _goal, reminder: hhmm);
    final granted = await ReminderService.instance.requestPermission();
    if (granted) {
      widget.store.updateSettings(remindersEnabled: true);
      await ReminderService.instance.scheduleDaily(hhmm);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ContentColumn(
          maxWidth: 560,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 24),
              const Center(child: MihrabMark(size: 72)),
              const SizedBox(height: 16),
              Text(
                'OpenQuran Habit',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Build a daily Quran habit. Free and open source, '
                'no ads, no paywall, no tracking, no account.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              Text(
                'Your daily goal',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose a goal you can keep even on a busy day. '
                'You can change it any time.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                children: [
                  for (final g in [5, 10, 20, 50])
                    ChoiceChip(
                      label: Text('$g verses/day'),
                      selected: _goal == g,
                      onSelected: (_) => setState(() => _goal = g),
                    ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                'Daily reminder',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.alarm),
                title: Text(_reminder.format(context)),
                subtitle:
                    const Text('A gentle nudge, scheduled on your device'),
                trailing: OutlinedButton(
                  onPressed: _pickTime,
                  child: const Text('Change'),
                ),
              ),
              const SizedBox(height: 28),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your contract',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '“I will read $_goal verses of the Quran every day, '
                        'for the sake of Allah, and I will be kind to myself '
                        'on the days I fall short, then begin again.”',
                      ),
                      const SizedBox(height: 12),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('I accept this goal'),
                        value: _accepted,
                        onChanged: (v) =>
                            setState(() => _accepted = v ?? false),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _accepted ? _start : null,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Begin reading'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store, required this.api});

  final AppStore store;
  final QuranApi api;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final api = widget.api;
    final pages = <Widget>[
      HomeScreen(
        store: store,
        api: api,
        goToRead: () => setState(() => _index = 1),
      ),
      ReadScreen(store: store, api: api),
      MushafScreen(store: store, active: _index == 2),
      ExploreScreen(store: store, api: api),
      CircleScreen(store: store),
      SearchScreen(store: store, api: api),
      BookmarksScreen(store: store, api: api),
      SettingsScreen(store: store),
    ];
    const titles = [
      'Home',
      'Reading',
      'Mushaf',
      'Explore',
      'Leaderboard',
      'Search',
      'Saved',
      'Settings',
    ];
    // Two designed shells: the phone bottom bar carries five
    // destinations (Home, Reading, Explore, Leaderboard, Settings);
    // Mushaf, Search and Saved stay reachable as pushed screens from
    // Home and Explore. The tablet rail keeps all eight. Selected
    // state is shape (filled icon) plus label, never color alone.
    const destinations = <({IconData icon, IconData selected, String label})>[
      (icon: Icons.home_outlined, selected: Icons.home, label: 'Home'),
      (
        icon: Icons.menu_book_outlined,
        selected: Icons.menu_book,
        label: 'Reading',
      ),
      (icon: Icons.book_outlined, selected: Icons.book, label: 'Mushaf'),
      (
        icon: Icons.diamond_outlined,
        selected: Icons.diamond,
        label: 'Explore',
      ),
      (
        icon: Icons.emoji_events_outlined,
        selected: Icons.emoji_events,
        label: 'Leaderboard',
      ),
      (icon: Icons.search, selected: Icons.search, label: 'Search'),
      (
        icon: Icons.bookmark_border,
        selected: Icons.bookmark,
        label: 'Saved',
      ),
      (
        icon: Icons.settings_outlined,
        selected: Icons.settings,
        label: 'Settings',
      ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 840;
    // Phone destinations map onto the full page list above.
    const phonePages = [0, 1, 3, 4, 7];
    final phoneIndex = phonePages.indexOf(_index);
    // A rail-only page (Mushaf/Search/Saved) selected before shrinking
    // to phone width highlights Explore, its parent entry point.
    final phoneSelected = phoneIndex >= 0 ? phoneIndex : 2;
    final body = AnimatedBuilder(
      animation: store,
      builder: (context, _) => IndexedStack(index: _index, children: pages),
    );
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const MihrabMark(size: 32),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                titles[_index],
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: store.darkTheme ? 'Light theme' : 'Dark theme',
            icon: Icon(
              store.darkTheme
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: () => store.updateSettings(darkTheme: !store.darkTheme),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: wide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selected),
                        label: Text(d.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: phoneSelected,
              onDestinationSelected: (i) =>
                  setState(() => _index = phonePages[i]),
              destinations: [
                for (final page in phonePages)
                  NavigationDestination(
                    icon: Icon(destinations[page].icon),
                    selectedIcon: Icon(destinations[page].selected),
                    label: destinations[page].label,
                    tooltip: destinations[page].label,
                  ),
              ],
            ),
    );
  }
}
