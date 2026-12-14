import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backup.dart';
import 'state.dart';

/// Optional Supabase backend: accounts, circle leaderboards, challenge
/// sync, gem likes/comments and cloud backup restore points.
///
/// Local-first contract: with no `--dart-define=SUPABASE_URL=...` and
/// `--dart-define=SUPABASE_ANON_KEY=...`, [isConfigured] is false and
/// every method is a no-op / throws [BackendUnavailable]. The app is
/// fully usable with no account and no backend.
///
/// The anon key is publishable (Row Level Security protects the data).
/// The service_role key must NEVER be put in the app.
class BackendUnavailable implements Exception {
  BackendUnavailable([
    this.message = 'Online sync is not configured in this build. '
        'Everything still works on this device.',
  ]);
  final String message;
  @override
  String toString() => message;
}

class CircleInfo {
  CircleInfo({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.isOwner,
  });
  final String id;
  final String name;
  final String inviteCode;
  final bool isOwner;
}

class CloudBackupInfo {
  CloudBackupInfo({
    required this.id,
    required this.label,
    required this.createdAt,
    required this.sizeBytes,
    required this.schemaVersion,
  });
  final String id;
  final String label;
  final DateTime createdAt;
  final int sizeBytes;
  final int schemaVersion;
}

class RemoteComment {
  RemoteComment({
    required this.id,
    required this.body,
    required this.displayName,
    required this.createdAt,
    required this.isMine,
  });
  final String id;
  final String body;
  final String displayName;
  final DateTime createdAt;
  final bool isMine;
}

class BackendService extends ChangeNotifier {
  BackendService._();
  static final BackendService instance = BackendService._();

  static const String _url = String.fromEnvironment('SUPABASE_URL');
  static const String _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  bool _initialized = false;
  StreamSubscription<AuthState>? _authSub;
  String? displayName;
  String? lastSyncStatus;

  bool get isConfigured => _url.isNotEmpty && _anonKey.isNotEmpty;
  bool get isSignedIn => isConfigured && _client.auth.currentUser != null;
  String? get userEmail =>
      isConfigured ? _client.auth.currentUser?.email : null;
  String? get userId => isConfigured ? _client.auth.currentUser?.id : null;

  SupabaseClient get _client {
    if (!isConfigured || !_initialized) throw BackendUnavailable();
    return Supabase.instance.client;
  }

  Future<void> init() async {
    if (!isConfigured || _initialized) return;
    await Supabase.initialize(url: _url, anonKey: _anonKey);
    _initialized = true;
    _authSub = _client.auth.onAuthStateChange.listen((_) async {
      await _loadProfile();
      notifyListeners();
    });
    await _loadProfile();
    notifyListeners();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    if (!isSignedIn) {
      displayName = null;
      return;
    }
    try {
      final row = await _client
          .from('profiles')
          .select('display_name')
          .eq('id', userId!)
          .maybeSingle();
      displayName = row?['display_name'] as String?;
    } catch (_) {
      // Profile row is created by a DB trigger; a transient failure here
      // should never block local use.
    }
  }

  // --- Auth ---------------------------------------------------------------

  Future<void> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    final res = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'display_name': name.trim()},
      emailRedirectTo: 'app.openquran://login-callback',
    );
    if (res.user != null && name.trim().isNotEmpty) {
      await updateDisplayName(name.trim());
    }
    notifyListeners();
  }

  Future<void> signIn({required String email, required String password}) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    await _loadProfile();
    notifyListeners();
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
    displayName = null;
    lastSyncStatus = null;
    notifyListeners();
  }

  Future<void> resetPassword(String email) async {
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: 'app.openquran://login-callback',
    );
  }

  Future<void> updateDisplayName(String name) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client.from('profiles').upsert({
      'id': userId,
      'display_name': name.trim(),
    });
    displayName = name.trim();
    notifyListeners();
  }

  // --- Reading-day sync -----------------------------------------------------

  /// Push the last [days] reading days, then pull remote days and merge
  /// (max wins, so sync never reduces local progress).
  Future<String> syncReadingDays(AppStore store, {int days = 60}) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in to sync.');
    final now = DateTime.now();
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < days; i++) {
      final d = now.subtract(Duration(days: i));
      final stats = store.byDate[dayKey(d)];
      if (stats == null) continue;
      rows.add({
        'user_id': userId,
        'day': dayKey(d),
        'verses': stats.verses.clamp(0, 6236),
        'seconds': stats.seconds.clamp(0, 86400),
        'hasanat': (stats.hasanat + stats.bonus).clamp(0, 10000000),
        'pages': stats.pages.length.clamp(0, 604),
        'goal': store.goal.clamp(1, 1000),
      });
    }
    if (rows.isNotEmpty) {
      await _client.from('reading_days').upsert(rows);
    }
    final remote = await _client
        .from('reading_days')
        .select()
        .eq('user_id', userId!)
        .order('day', ascending: false)
        .limit(days);
    var merged = 0;
    for (final raw in remote as List) {
      final row = Map<String, dynamic>.from(raw as Map);
      final day = '${row['day']}';
      final local = store.byDate[day] ?? DayStats();
      final combined = mergeDayStats(local, row);
      if (combined.verses != local.verses ||
          combined.seconds != local.seconds ||
          combined.hasanat != local.hasanat) {
        store.applySyncedDay(day, combined);
        merged++;
      }
    }
    lastSyncStatus =
        'Synced ${rows.length} day(s) up, merged $merged day(s) down · '
        '${DateTime.now().hour.toString().padLeft(2, '0')}:'
        '${DateTime.now().minute.toString().padLeft(2, '0')}';
    notifyListeners();
    return lastSyncStatus!;
  }

  // --- Circles + leaderboards ----------------------------------------------

  Future<CircleInfo> createCircle(String name) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    final res = await _client.rpc(
      'create_circle',
      params: {'p_name': name.trim()},
    );
    final row = Map<String, dynamic>.from((res as List).first as Map);
    return CircleInfo(
      id: '${row['circle_id']}',
      name: name.trim(),
      inviteCode: '${row['invite_code']}',
      isOwner: true,
    );
  }

  Future<void> joinCircle(String code) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client.rpc('join_circle_by_code', params: {'p_code': code.trim()});
  }

  Future<List<CircleInfo>> myCircles() async {
    if (!isSignedIn) return const [];
    final memberships = await _client
        .from('circle_members')
        .select('circle_id, role')
        .eq('user_id', userId!);
    final ids = [
      for (final m in memberships as List) '${(m as Map)['circle_id']}',
    ];
    if (ids.isEmpty) return const [];
    final roles = {
      for (final m in memberships) '${(m as Map)['circle_id']}': '${m['role']}',
    };
    final circles = await _client
        .from('circles')
        .select('id, name, invite_code, owner_id')
        .inFilter('id', ids);
    return [
      for (final raw in circles as List)
        CircleInfo(
          id: '${(raw as Map)['id']}',
          name: '${raw['name']}',
          inviteCode: '${raw['invite_code']}',
          isOwner: roles['${raw['id']}'] == 'owner',
        ),
    ];
  }

  Future<List<Map<String, dynamic>>> leaderboard(
    String circleId, {
    String period = 'week',
  }) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    final res = await _client.rpc(
      'circle_leaderboard',
      params: {'p_circle_id': circleId, 'p_period': period},
    );
    return rankLeaderboard([
      for (final raw in res as List) Map<String, dynamic>.from(raw as Map),
    ]);
  }

  Future<void> leaveCircle(String circleId) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client
        .from('circle_members')
        .delete()
        .eq('circle_id', circleId)
        .eq('user_id', userId!);
  }

  // --- Challenges ------------------------------------------------------------

  Future<void> syncChallenge(
    String challengeId, {
    required bool joined,
    bool ramadan = false,
    String? startedOn,
  }) async {
    if (!isSignedIn) return; // local-only is fine
    if (joined) {
      await _client.from('challenge_enrollments').upsert({
        'user_id': userId,
        'challenge_id': challengeId,
        'started_on': startedOn ?? dayKey(DateTime.now()),
        'ramadan': ramadan,
      });
    } else {
      await _client
          .from('challenge_enrollments')
          .delete()
          .eq('user_id', userId!)
          .eq('challenge_id', challengeId);
    }
  }

  // --- Gems ------------------------------------------------------------------

  Future<int> gemLikeCount(String gemId) async {
    if (!isConfigured) return 0;
    final res = await _client.rpc(
      'gem_like_count',
      params: {'p_gem_id': gemId},
    );
    return (res as num?)?.toInt() ?? 0;
  }

  Future<void> setGemLike(String gemId, bool liked) async {
    if (!isSignedIn) return;
    if (liked) {
      await _client.from('gem_likes').upsert({
        'user_id': userId,
        'gem_id': gemId,
      });
    } else {
      await _client
          .from('gem_likes')
          .delete()
          .eq('user_id', userId!)
          .eq('gem_id', gemId);
    }
  }

  Future<List<RemoteComment>> gemComments(String gemId) async {
    if (!isSignedIn) return const [];
    final rows = await _client
        .from('gem_comments')
        .select('id, body, created_at, user_id, profiles(display_name)')
        .eq('gem_id', gemId)
        .eq('is_hidden', false)
        .order('created_at', ascending: true)
        .limit(100);
    return [
      for (final raw in rows as List)
        RemoteComment(
          id: '${(raw as Map)['id']}',
          body: '${raw['body']}',
          displayName:
              ((raw['profiles'] as Map?)?['display_name'] as String?) ??
                  'Reader',
          createdAt:
              DateTime.tryParse('${raw['created_at']}') ?? DateTime.now(),
          isMine: '${raw['user_id']}' == userId,
        ),
    ];
  }

  Future<void> postGemComment(String gemId, String body) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in to comment online.');
    await _client.from('gem_comments').insert({
      'user_id': userId,
      'gem_id': gemId,
      'body': body.trim(),
    });
  }

  Future<void> deleteGemComment(String commentId) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client.from('gem_comments').delete().eq('id', commentId);
  }

  Future<void> reportComment(String commentId, String reason) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client.from('reports').insert({
      'reporter_id': userId,
      'comment_id': commentId,
      'reason': reason,
    });
  }

  // --- Cloud backup restore points ------------------------------------------

  Future<CloudBackupInfo> backupToCloud(
    AppStore store, {
    String label = 'Backup',
  }) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in to back up online.');
    final backup = makeBackup(store.exportJson());
    final encoded = backup.encode();
    final size = utf8.encode(encoded).length;
    if (size > 5 * 1024 * 1024) {
      throw BackendUnavailable(
        'Backup is larger than the 5 MB cloud limit. '
        'Export a local backup file instead.',
      );
    }
    final row = await _client
        .from('user_backups')
        .insert({
          'user_id': userId,
          'label': label,
          'schema_version': backup.schemaVersion,
          'payload': backup.toJson(),
          'checksum': backup.checksum,
          'size_bytes': size,
        })
        .select('id, label, created_at, size_bytes, schema_version')
        .single();
    store.markBackupDone();
    return CloudBackupInfo(
      id: '${row['id']}',
      label: '${row['label']}',
      createdAt: DateTime.tryParse('${row['created_at']}') ?? DateTime.now(),
      sizeBytes: (row['size_bytes'] as num?)?.toInt() ?? size,
      schemaVersion: (row['schema_version'] as num?)?.toInt() ?? 1,
    );
  }

  Future<List<CloudBackupInfo>> listCloudBackups() async {
    if (!isSignedIn) return const [];
    final rows = await _client
        .from('user_backups')
        .select('id, label, created_at, size_bytes, schema_version')
        .eq('user_id', userId!)
        .order('created_at', ascending: false)
        .limit(10);
    return [
      for (final raw in rows as List)
        CloudBackupInfo(
          id: '${(raw as Map)['id']}',
          label: '${raw['label']}',
          createdAt:
              DateTime.tryParse('${raw['created_at']}') ?? DateTime.now(),
          sizeBytes: (raw['size_bytes'] as num?)?.toInt() ?? 0,
          schemaVersion: (raw['schema_version'] as num?)?.toInt() ?? 1,
        ),
    ];
  }

  /// Fetch + validate a cloud restore point. Throws [BackupException]
  /// if the stored payload fails checksum/shape validation.
  Future<BackupFile> fetchCloudBackup(String backupId) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    final row = await _client
        .from('user_backups')
        .select('payload')
        .eq('id', backupId)
        .eq('user_id', userId!)
        .single();
    return parseBackup(jsonEncode(row['payload']));
  }

  Future<void> deleteCloudBackup(String backupId) async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client
        .from('user_backups')
        .delete()
        .eq('id', backupId)
        .eq('user_id', userId!);
  }

  Future<void> deleteMyData() async {
    if (!isSignedIn) throw BackendUnavailable('Sign in first.');
    await _client.rpc('delete_my_data');
    await signOut();
  }
}
