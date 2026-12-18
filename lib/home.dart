import 'dart:math';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'free_reading.dart';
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
        // One focal point per screen (antislop liveliness): today's
        // goal on deep emerald, brass progress ring, Continue action.
        Card(
          color: OqColors.emerald,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(OqRadius.card),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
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
                        color: OqColors.brass,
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
                        children: [
                          for (final g in [5, 10, 20, 50])
                            ChoiceChip(
                              label: Text('$g/day'),
                              selected: store.goal == g,
                              onSelected: (_) => store.setGoal(g),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (store.lastRead != null)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: OqColors.brass,
                            foregroundColor: OqColors.emeraldDeep,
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
                            backgroundColor: OqColors.brass,
                            foregroundColor: OqColors.emeraldDeep,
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
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.95,
          children: [
            _StatCard(value: '${store.totalHasanat}', label: 'hasanat (est.)'),
            _StatCard(value: '${store.totalVerses}', label: 'verses read'),
            _StatCard(value: '${store.totalMinutes}', label: 'minutes'),
            _StatCard(value: '${store.allPages.length}', label: 'pages'),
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
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your week',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final d in store.week)
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              '${d.verses}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height:
                                  8 + (d.verses.clamp(0, 30) * 2).toDouble(),
                              width: 22,
                              decoration: BoxDecoration(
                                color: d.verses >= store.goal && d.verses > 0
                                    ? OqColors.brass
                                    : Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(d.label),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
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
                      style: TextStyle(fontSize: store.fontSize, height: 2),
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
                Text('Badges', style: Theme.of(context).textTheme.titleMedium),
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

class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              child: Text(value, style: Theme.of(context).textTheme.titleLarge),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
