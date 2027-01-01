import 'dart:math';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'bookmarks_ui.dart';
import 'free_reading.dart';
import 'mushaf.dart';
import 'read.dart';
import 'starting_point.dart';
import 'state.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.api,
    required this.goToRead,
  });

  final AppStore store;
  final QuranApi api;
  final VoidCallback goToRead;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<dynamic> _daily;

  @override
  void initState() {
    super.initState();
    _daily = widget.api.fetchDailyVerse(widget.store.translation);
  }

  void _openReader(int surah, int ayah) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          store: widget.store,
          api: widget.api,
          surah: surah,
          initialAyah: ayah,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final level = levelFor(store.totalVerses);
    final today = store.today;
    return ContentColumn(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          Text(
            'Assalamu alaikum',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Small, consistent reading beats occasional long sessions. '
            'Your goal today: ${store.goal} verses.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          // One focal point per screen: today's goal on the purple
          // gradient, mint progress ring, week circles, Continue action.
          OqGradientCard(
            gradient: OqGradients.hero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 110,
                      height: 110,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: store.goalProgress,
                            strokeWidth: 10,
                            color: OqColors.mint,
                            backgroundColor: Colors.white24,
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${(store.goalProgress * 100).round()}%',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(color: Colors.white),
                                ),
                                Text(
                                  '${today.verses}/${store.goal} verses',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: Colors.white70),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            store.goalMet
                                ? 'Goal complete, alhamdulillah'
                                : 'Keep going, one ayah at a time',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            style: const TextStyle(color: Colors.white70),
                            '${store.streak}-day streak'
                            '${store.isPaused ? ' (paused)' : ''} · '
                            'Level: ${level.name}'
                            '${level.nextAt != null ? ' · ${level.nextAt! - store.totalVerses} verses to ${level.nextName}' : ''}',
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final g in [5, 10, 20, 50])
                                _GoalPill(
                                  label: '$g/day',
                                  selected: store.goal == g,
                                  onTap: () => store.setGoal(g),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (store.lastRead != null)
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: OqColors.mint,
                                foregroundColor: OqColors.mintDeep,
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => _openReader(
                                (store.lastRead!['surah'] as num).toInt(),
                                (store.lastRead!['ayah'] as num).toInt(),
                              ),
                              child: Text(
                                'Continue: ${store.lastRead!['name']} ${store.lastRead!['surah']}:${store.lastRead!['ayah']}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            )
                          else
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: OqColors.mint,
                                foregroundColor: OqColors.mintDeep,
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => _openReader(1, 1),
                              child: const Text('Start with Al-Faatiha'),
                            ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white70,
                            ),
                            onPressed: () =>
                                showStartingPointDialog(context, store),
                            child: const Text(
                              'Set my starting point',
                            ),
                          ),
                          if (store.goalMet && !store.bonusClaimedToday) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                              ),
                              onPressed: () {
                                final amount = store.claimBonus();
                                if (amount > 0 && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Bonus claimed: +$amount hasanat (estimate)',
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.card_giftcard),
                              label: Text(
                                'Claim bonus +${bonusForGoal(store.goal)}',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(color: Colors.white24, height: 1),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Your week',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${store.weekVerses} verses',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final d in store.week)
                      _WeekCircle(
                        label: d.label,
                        verses: d.verses,
                        goalMet: d.verses >= store.goal && d.verses > 0,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Mushaf / Search / Saved live off the phone nav bar; they stay
          // one tap away here (and from Explore) as pushed screens.
          Row(
            children: [
              Expanded(
                child: _QuickAccess(
                  icon: Icons.book_outlined,
                  label: 'Mushaf',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Mushaf')),
                        body: MushafScreen(store: store),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickAccess(
                  icon: Icons.search,
                  label: 'Search',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Search')),
                        body: SearchScreen(store: store, api: widget.api),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickAccess(
                  icon: Icons.bookmark_border,
                  label: 'Saved',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Saved')),
                        body: BookmarksScreen(store: store, api: widget.api),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Free reading',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Read a random surah or ayah, or browse anywhere. '
                    'Free reading does not change your progress, streak, '
                    'or regular reading position.',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          final pick = randomAyah(Random());
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ReaderScreen(
                                store: store,
                                api: widget.api,
                                surah: pick.surah,
                                initialAyah: pick.ayah,
                                freeMode: true,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.shuffle),
                        label: const Text('Random ayah'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ReaderScreen(
                                store: store,
                                api: widget.api,
                                surah: randomSurah(Random()),
                                freeMode: true,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.menu_book_outlined),
                        label: const Text('Random surah'),
                      ),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: const Text('Free reading'),
                              ),
                              body: ReadScreen(
                                store: store,
                                api: widget.api,
                                freeMode: true,
                              ),
                            ),
                          ),
                        ),
                        child: const Text('Browse surahs'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Streak tools',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Freezes available: ${store.freezesAvailable}. '
                    'A freeze protects your streak for one missed day. '
                    'Pausing preserves it while you travel or are unwell.',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: store.freezesAvailable > 0
                            ? () {
                                final ok = store.useFreeze();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Streak freeze applied.'
                                          : 'No missed day to freeze right now.',
                                    ),
                                  ),
                                );
                              }
                            : null,
                        icon: const Icon(Icons.ac_unit),
                        label: const Text('Use freeze'),
                      ),
                      if (!store.isPaused)
                        OutlinedButton.icon(
                          onPressed: () => store.pauseStreak(7),
                          icon: const Icon(Icons.pause_circle_outline),
                          label: const Text('Pause 7 days'),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: store.resumeStreak,
                          icon: const Icon(Icons.play_circle_outline),
                          label: Text(
                            'Resume (paused until ${store.pausedUntil})',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.1,
            children: [
              _StatCard(
                icon: Icons.auto_awesome_outlined,
                value: '${store.totalHasanat}',
                label: 'hasanat (est.)',
              ),
              _StatCard(
                icon: Icons.menu_book_outlined,
                value: '${store.totalVerses}',
                label: 'verses read',
              ),
              _StatCard(
                icon: Icons.schedule_outlined,
                value: '${store.totalMinutes}',
                label: 'minutes',
              ),
              _StatCard(
                icon: Icons.layers_outlined,
                value: '${store.allPages.length}',
                label: 'pages',
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              'Hasanat is a motivational estimate (10 per Arabic letter). '
              'Allah knows best; it is not a guarantee.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          FutureBuilder<dynamic>(
            future: _daily,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verse of the day',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'It could not load. Your bundled reading still '
                          'works offline in the Read tab.',
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => setState(
                            () => _daily = widget.api
                                .fetchDailyVerse(widget.store.translation),
                          ),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                        SizedBox(width: 14),
                        Text('Loading verse of the day…'),
                      ],
                    ),
                  ),
                );
              }
              final daily = snapshot.data;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Verse of the day · ${daily.ref}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        daily.arabic as String,
                        textAlign: TextAlign.right,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                            fontFamily: OqFonts.arabic,
                            fontFamilyFallback: OqFonts.arabicFallback,
                            fontSize: store.fontSize * 1.3,
                            height: 1.9),
                      ),
                      const SizedBox(height: 8),
                      Text(daily.translation as String),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => _openReader(
                              daily.surah as int,
                              daily.ayah as int,
                            ),
                            child: const Text('Read in context'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => Share.share(
                              '${daily.arabic}\n\n${daily.translation}\n${daily.ref}\n\nShared from OpenQuran Habit',
                            ),
                            icon: const Icon(Icons.share),
                            label: const Text('Share'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Badges',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in kBadges)
                        Tooltip(
                          message: b.description,
                          child: Chip(
                            avatar: Icon(
                              badgeUnlocked(
                                b,
                                verses: store.totalVerses,
                                streak: store.streak,
                                pages: store.allPages.length,
                                minutes: store.totalMinutes,
                              )
                                  ? Icons.emoji_events
                                  : Icons.lock_outline,
                              size: 18,
                            ),
                            label: Text(b.title),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined stat tile for the 2x2 grid: hairline border, radius 24,
/// no fill beyond the card surface, mint/purple icon chip.
class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(OqRadius.card),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: scheme.onSecondaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One day of the week row inside the gradient goal card: mint-filled
/// with a check when the goal was met, outlined when some verses were
/// read, faint when none. State is shape + icon, never colour alone.
class _WeekCircle extends StatelessWidget {
  const _WeekCircle({
    required this.label,
    required this.verses,
    required this.goalMet,
  });

  final String label;
  final int verses;
  final bool goalMet;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $verses verses${goalMet ? ', goal met' : ''}',
      child: Column(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: goalMet ? OqColors.mint : Colors.white12,
              border: Border.all(
                color: goalMet
                    ? OqColors.mint
                    : verses > 0
                        ? Colors.white70
                        : Colors.white24,
                width: 1.5,
              ),
            ),
            child: goalMet
                ? const Icon(Icons.check, size: 18, color: OqColors.mintDeep)
                : Center(
                    child: Text(
                      verses > 0 ? '$verses' : '',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

/// Goal selector pill that stays readable on the purple gradient:
/// mint-filled when selected, translucent outline otherwise.
class _GoalPill extends StatelessWidget {
  const _GoalPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? OqColors.mint : Colors.white12,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? OqColors.mint : Colors.white38,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? OqColors.mintDeep : Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined shortcut tile (Mushaf / Search / Saved) under the goal
/// card. Whole tile is the touch target.
class _QuickAccess extends StatelessWidget {
  const _QuickAccess({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(OqRadius.card);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: radius,
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Icon(icon, color: scheme.primary),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
