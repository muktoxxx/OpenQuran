import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'backend.dart';
import 'bookmarks_ui.dart';
import 'dua.dart';
import 'mushaf.dart';
import 'read.dart';
import 'state.dart';
import 'theme.dart';

/// Original short reflections written for OpenQuran Habit.
/// Verse references are given so readers can open the full passage;
/// no third-party app content is reproduced.
class Gem {
  const Gem(this.id, this.title, this.reference, this.body);
  final String id;
  final String title;
  final String reference;
  final String body;
}

const List<Gem> kGems = [
  Gem(
    'gem-small-deeds',
    'Small, but every day',
    'Reflect with: Al-Muzzammil 73:20',
    'A page a day feels almost too small to matter — until a year passes '
        'and you have read the whole Book. Consistency quietly outruns '
        'intensity. Set a goal you can keep on your worst day, not your best.',
  ),
  Gem(
    'gem-remembrance',
    'Hearts find rest',
    'Reflect with: Ar-Ra\'d 13:28',
    'Anxiety often comes from carrying everything alone. A few minutes '
        'with the Quran each morning is a way of handing the weight back, '
        'verse by verse, before the day starts asking things of you.',
  ),
  Gem(
    'gem-patience',
    'Patience is a practice',
    'Reflect with: Al-Baqarah 2:153',
    'Patience in the Quran is not passive waiting; it is paired with '
        'prayer, an action. When something is hard, do the next small '
        'right thing — read, pray, breathe — and let time do its part.',
  ),
  Gem(
    'gem-gratitude',
    'Count what you have',
    'Reflect with: Ibrahim 14:7',
    'Gratitude changes what you notice. Try naming three blessings after '
        'your reading today. The habit of noticing is itself a form of '
        'worship, and it makes tomorrow\'s reading easier to start.',
  ),
  Gem(
    'gem-mercy',
    'Begin with mercy',
    'Reflect with: Al-Faatiha 1:1–3',
    'Almost every surah opens with mercy before anything else. Whatever '
        'you are carrying into your reading today, you are met first with '
        'compassion, not criticism. Start there.',
  ),
  Gem(
    'gem-light',
    'Light upon light',
    'Reflect with: An-Nur 24:35',
    'Understanding rarely arrives all at once. It layers — a verse you '
        'read last year suddenly explains a verse you read today. Keep '
        'showing up; the light compounds.',
  ),
];

class ExploreScreen extends StatelessWidget {
  const ExploreScreen({super.key, required this.store, required this.api});

  final AppStore store;
  final QuranApi api;

  @override
  Widget build(BuildContext context) {
    return ContentColumn(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          Text('Explore', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 4),
          Text(
            BackendService.instance.isSignedIn
                ? 'Short original reflections, challenges and your reading '
                    'circle. You are signed in, so gem likes/comments and '
                    'challenge joins sync to your account.'
                : 'Short original reflections, challenges and your reading '
                    'circle. Likes, comments and circle data stay on this '
                    'device unless you sign in under Settings → Account.',
          ),
          const SizedBox(height: 16),
          for (final dua in kDuas) ...[
            DuaEntryCard(dua: dua),
            const SizedBox(height: 16),
          ],
          // Mushaf / Search / Saved are off the phone nav bar; Explore is
          // their home, as gradient entry cards (also on Home).
          _ExploreAccess(
            gradient: OqGradients.exploreAt(0),
            icon: Icons.book_outlined,
            title: 'Mushaf',
            subtitle: 'Read page by page, as printed',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Mushaf')),
                  body: MushafScreen(store: store),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _ExploreAccess(
                  gradient: OqGradients.exploreAt(2),
                  icon: Icons.search,
                  title: 'Search',
                  subtitle: 'Find a word or theme',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Search')),
                        body: SearchScreen(store: store, api: api),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ExploreAccess(
                  gradient: OqGradients.exploreAt(3),
                  icon: Icons.bookmark_border,
                  title: 'Saved',
                  subtitle: 'Bookmarks and notes',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Saved')),
                        body: BookmarksScreen(store: store, api: api),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Gems', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (var i = 0; i < kGems.length; i++)
            _GemCard(store: store, gem: kGems[i], gradientIndex: i),
          const SizedBox(height: 16),
          Text('Challenges', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          _ChallengeCard(
            store: store,
            gradientIndex: 1,
            id: 'challenge-7',
            title: '7-Day Consistency',
            description: 'Meet your daily verse goal on 7 days.',
            windowDays: 7,
          ),
          _ChallengeCard(
            store: store,
            gradientIndex: 4,
            id: 'challenge-30',
            title: '30-Day Journey',
            description: 'Meet your daily verse goal across a 30-day window.',
            windowDays: 30,
          ),
          _ChallengeCard(
            store: store,
            gradientIndex: 5,
            id: 'challenge-ramadan',
            title: 'Ramadan Mode (30 days)',
            description:
                'A month of daily reading with your goal. Join when Ramadan '
                'begins, or any month you want to make special.',
            windowDays: 30,
            ramadan: true,
          ),
        ],
      ),
    );
  }
}

class _GemCard extends StatefulWidget {
  const _GemCard({
    required this.store,
    required this.gem,
    required this.gradientIndex,
  });

  final AppStore store;
  final Gem gem;
  final int gradientIndex;

  @override
  State<_GemCard> createState() => _GemCardState();
}

class _GemCardState extends State<_GemCard> {
  final TextEditingController _comment = TextEditingController();
  bool _showComments = false;
  List<RemoteComment> _remoteComments = const [];
  int? _remoteLikeCount;
  bool _remoteLoaded = false;

  Future<void> _loadRemote() async {
    final backend = BackendService.instance;
    if (!backend.isSignedIn) return;
    try {
      final comments = await backend.gemComments(widget.gem.id);
      final count = await backend.gemLikeCount(widget.gem.id);
      if (mounted) {
        setState(() {
          _remoteComments = comments;
          _remoteLikeCount = count;
          _remoteLoaded = true;
        });
      }
    } catch (_) {
      // Online gems are an enhancement; local comments still work.
    }
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final gem = widget.gem;
    final liked = store.gemLikes.contains(gem.id);
    final comments = store.gemComments[gem.id] ?? const <String>[];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OqGradientCard(
        gradient: OqGradients.exploreAt(widget.gradientIndex),
        padding: const EdgeInsets.all(18),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: IconTheme.merge(
            data: const IconThemeData(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.diamond_outlined, color: OqColors.mint),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        gem.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: Colors.white),
                      ),
                    ),
                    IconButton(
                      tooltip: liked ? 'Unlike' : 'Like',
                      icon: Icon(
                        liked ? Icons.favorite : Icons.favorite_border,
                        color: liked ? OqColors.mint : Colors.white,
                      ),
                      onPressed: () {
                        store.toggleGemLike(gem.id);
                        final likedNow = store.gemLikes.contains(gem.id);
                        BackendService.instance
                            .setGemLike(gem.id, likedNow)
                            .then((_) => _loadRemote())
                            .catchError((_) {});
                      },
                    ),
                    IconButton(
                      tooltip: 'Share',
                      icon: const Icon(Icons.share),
                      onPressed: () => Share.share(
                        '${gem.title}\n${gem.reference}\n\n${gem.body}\n\n'
                        'Shared from OpenQuran Habit',
                      ),
                    ),
                  ],
                ),
                Text(
                  gem.reference,
                  style: const TextStyle(color: OqColors.mint),
                ),
                const SizedBox(height: 8),
                Text(gem.body),
                const SizedBox(height: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: () {
                    setState(() => _showComments = !_showComments);
                    if (_showComments && !_remoteLoaded) _loadRemote();
                  },
                  icon: const Icon(Icons.mode_comment_outlined),
                  label: Text(
                    BackendService.instance.isSignedIn
                        ? 'Comments (${comments.length} on device'
                            '${_remoteLikeCount == null ? '' : ' · $_remoteLikeCount likes online'})'
                        : 'Comments (${comments.length}) — on this device',
                  ),
                ),
                if (_showComments) ...[
                  if (BackendService.instance.isSignedIn) ...[
                    for (final c in _remoteComments)
                      ListTile(
                        dense: true,
                        textColor: Colors.white,
                        iconColor: Colors.white70,
                        leading: const Icon(Icons.cloud_outlined),
                        title: Text(c.body),
                        subtitle: Text(c.displayName),
                        trailing: c.isMine
                            ? IconButton(
                                tooltip: 'Delete my comment',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  await BackendService.instance
                                      .deleteGemComment(
                                    c.id,
                                  );
                                  await _loadRemote();
                                },
                              )
                            : IconButton(
                                tooltip: 'Report comment',
                                icon: const Icon(Icons.flag_outlined),
                                onPressed: () async {
                                  await BackendService.instance.reportComment(
                                    c.id,
                                    'Reported from app',
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Thanks — reported for moderation.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                              ),
                      ),
                    if (_remoteComments.isEmpty)
                      const ListTile(
                        dense: true,
                        textColor: Colors.white,
                        title: Text('No online comments yet.'),
                      ),
                  ],
                  for (final c in comments)
                    ListTile(
                      dense: true,
                      textColor: Colors.white,
                      iconColor: Colors.white70,
                      leading: const Icon(Icons.person_outline),
                      title: Text(c),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _comment,
                          decoration: const InputDecoration(
                            hintText: 'Add a reflection…',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () async {
                          final text = _comment.text.trim();
                          if (text.isEmpty) return;
                          if (BackendService.instance.isSignedIn) {
                            try {
                              await BackendService.instance.postGemComment(
                                gem.id,
                                text,
                              );
                              await _loadRemote();
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$e')),
                                );
                              }
                              return;
                            }
                          } else {
                            store.addGemComment(gem.id, text);
                          }
                          _comment.clear();
                        },
                        child: const Text('Post'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({
    required this.store,
    required this.gradientIndex,
    required this.id,
    required this.title,
    required this.description,
    required this.windowDays,
    this.ramadan = false,
  });

  final AppStore store;
  final int gradientIndex;
  final String id;
  final String title;
  final String description;
  final int windowDays;
  final bool ramadan;

  @override
  Widget build(BuildContext context) {
    final joined = store.challenges.containsKey(id);
    final done = joined ? store.challengeGoalDays(id, windowDays) : 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OqGradientCard(
        gradient: OqGradients.exploreAt(gradientIndex),
        padding: const EdgeInsets.all(18),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: IconTheme.merge(
            data: const IconThemeData(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      ramadan
                          ? Icons.nightlight_round
                          : Icons.emoji_events_outlined,
                      color: OqColors.mint,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: Colors.white),
                      ),
                    ),
                    if (joined)
                      TextButton(
                        style:
                            TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed: () {
                          store.leaveChallenge(id);
                          BackendService.instance
                              .syncChallenge(id, joined: false)
                              .catchError((_) {});
                        },
                        child: const Text('Leave'),
                      )
                    else
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: OqColors.mint,
                          foregroundColor: OqColors.mintDeep,
                          shape: const StadiumBorder(),
                        ),
                        onPressed: () {
                          store.joinChallenge(id, ramadan: ramadan);
                          BackendService.instance
                              .syncChallenge(
                                id,
                                joined: true,
                                ramadan: ramadan,
                                startedOn:
                                    store.challenges[id]?['start'] as String?,
                              )
                              .catchError((_) {});
                        },
                        child: const Text('Join'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(description),
                if (joined) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: windowDays == 0
                        ? 0
                        : (done / windowDays).clamp(0.0, 1.0),
                    color: OqColors.mint,
                    backgroundColor: Colors.white24,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$done of $windowDays goal days · started ${store.challenges[id]!['start']}',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gradient entry card to a pushed screen (Mushaf / Search / Saved).
class _ExploreAccess extends StatelessWidget {
  const _ExploreAccess({
    required this.gradient,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final LinearGradient gradient;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OqGradientCard(
        gradient: gradient,
        onTap: onTap,
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: Colors.white24,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white70),
          ],
        ),
      ),
    );
  }
}

class CircleScreen extends StatefulWidget {
  const CircleScreen({super.key, required this.store});

  final AppStore store;

  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final members = <Map<String, dynamic>>[
      {
        'name': 'You',
        'verses': store.totalVerses,
        'weekVerses': store.weekVerses,
        'you': true,
      },
      ...store.circle,
    ]..sort(
        (a, b) => ((b['weekVerses'] as num?)?.toInt() ?? 0).compareTo(
          (a['weekVerses'] as num?)?.toInt() ?? 0,
        ),
      );
    return ContentColumn(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
        children: [
          Text(
            'Leaderboard',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            BackendService.instance.isSignedIn
                ? 'Online circles below are private to their members. '
                    'The local circle further down stays on this device.'
                : 'A private family/friends leaderboard stored on this '
                    'device. Sign in under Settings → Account for online '
                    'circles that sync across devices — optional, always.',
          ),
          const SizedBox(height: 16),
          if (BackendService.instance.isConfigured)
            _OnlineCircles(store: store),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < members.length; i++)
                  ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text('${members[i]['name']}'),
                    subtitle: Text(
                      '${members[i]['weekVerses']} verses this week · ${members[i]['verses']} total',
                    ),
                    trailing: members[i]['you'] == true
                        ? const Chip(label: Text('You'))
                        : Wrap(
                            spacing: 4,
                            children: [
                              IconButton(
                                tooltip: 'Add a verse',
                                icon: const Icon(Icons.add),
                                onPressed: () {
                                  final index =
                                      store.circle.indexOf(members[i]);
                                  if (index >= 0) store.buddyAddVerse(index);
                                },
                              ),
                              IconButton(
                                tooltip: 'Remove',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () {
                                  final index =
                                      store.circle.indexOf(members[i]);
                                  if (index >= 0) store.removeBuddy(index);
                                },
                              ),
                            ],
                          ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    hintText: 'Add a family member or friend…',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (v) {
                    store.addBuddy(v);
                    _name.clear();
                  },
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () {
                  store.addBuddy(_name.text);
                  _name.clear();
                },
                child: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => Share.share(
              'Join my Quran reading circle on OpenQuran Habit — '
              'a free, open-source daily Quran habit app with no ads and no paywall. '
              'My goal is ${store.goal} verses a day. Let\'s keep each other consistent!',
            ),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Invite a buddy'),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Levels',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final level in kLevels)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        store.totalVerses >= (level[0] as int)
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(level[1] as String),
                      trailing: Text('${level[0]} verses'),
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

/// Online circles + private leaderboards (Supabase). Shown only when a
/// backend is configured; the local circle above/below is unchanged.
class _OnlineCircles extends StatefulWidget {
  const _OnlineCircles({required this.store});
  final AppStore store;

  @override
  State<_OnlineCircles> createState() => _OnlineCirclesState();
}

class _OnlineCirclesState extends State<_OnlineCircles> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  List<CircleInfo> _circles = const [];
  String? _selectedId;
  String _period = 'week';
  List<Map<String, dynamic>> _board = const [];
  bool _busy = false;
  String? _error;

  BackendService get backend => BackendService.instance;

  @override
  void initState() {
    super.initState();
    if (backend.isSignedIn) _refresh();
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final circles = await backend.myCircles();
      if (!mounted) return;
      setState(() => _circles = circles);
      if (circles.isNotEmpty) {
        await _loadBoard(_selectedId ?? circles.first.id);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadBoard(String circleId) async {
    final board = await backend.leaderboard(circleId, period: _period);
    if (mounted) {
      setState(() {
        _selectedId = circleId;
        _board = board;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Make sure today's reading is on the server before ranking.
      await backend.syncReadingDays(widget.store);
      await action();
      await _refresh();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!backend.isSignedIn) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Online circles: sign in under Settings → Account to create '
            'or join a synced circle with a private leaderboard.',
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Online circles',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Colors.red.shade700)),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                      hintText: 'New circle name…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy || _name.text.trim().isEmpty
                      ? null
                      : () => _run(() async {
                            final circle = await backend.createCircle(
                              _name.text,
                            );
                            _name.clear();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Circle created. Invite code: '
                                    '${circle.inviteCode}',
                                  ),
                                ),
                              );
                            }
                          }),
                  child: const Text('Create'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    decoration: const InputDecoration(
                      hintText: 'Invite code from a friend…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _busy || _code.text.trim().isEmpty
                      ? null
                      : () => _run(() async {
                            await backend.joinCircle(_code.text);
                            _code.clear();
                          }),
                  child: const Text('Join'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_circles.isEmpty && !_busy)
              const Text(
                  'No online circles yet. Create one or join with a code.'),
            for (final circle in _circles)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _selectedId == circle.id
                      ? Icons.groups
                      : Icons.groups_outlined,
                ),
                title: Text(circle.name),
                subtitle: Text(
                  circle.isOwner
                      ? 'Owner · invite code ${circle.inviteCode}'
                      : 'Member · invite code ${circle.inviteCode}',
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      tooltip: 'Share invite code',
                      icon: const Icon(Icons.share),
                      onPressed: () => Share.share(
                        'Join my OpenQuran Habit reading circle '
                        '"${circle.name}" with invite code: '
                        '${circle.inviteCode}',
                      ),
                    ),
                    IconButton(
                      tooltip: 'Leave circle',
                      icon: const Icon(Icons.exit_to_app),
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                                await backend.leaveCircle(circle.id);
                                _selectedId = null;
                                _board = const [];
                              }),
                    ),
                  ],
                ),
                onTap: () => _run(() => _loadBoard(circle.id)),
              ),
            if (_selectedId != null) ...[
              const Divider(),
              Row(
                children: [
                  const Expanded(child: Text('Leaderboard')),
                  ChoiceChip(
                    label: const Text('This week'),
                    selected: _period == 'week',
                    onSelected: (_) {
                      setState(() => _period = 'week');
                      _run(() => _loadBoard(_selectedId!));
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('All time'),
                    selected: _period == 'all',
                    onSelected: (_) {
                      setState(() => _period = 'all');
                      _run(() => _loadBoard(_selectedId!));
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final row in _board)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(child: Text('${row['rank']}')),
                  title: Text('${row['display_name']}'),
                  subtitle: Text(
                    '${row['verses']} verses · ${row['goal_days']} goal days · '
                    '${row['active_days']} active days',
                  ),
                  trailing: '${row['user_id']}' == backend.userId
                      ? const Chip(label: Text('You'))
                      : null,
                ),
              if (_board.isEmpty)
                const Text('No reading synced yet — tap Sync in Settings.'),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}
