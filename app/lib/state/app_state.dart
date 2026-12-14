import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../models/task_model.dart';
import '../models/meeting_model.dart';
import '../models/member_model.dart';
import '../models/activity_log_model.dart';
import '../models/app_settings_model.dart';
import '../models/connected_device_model.dart';
import '../models/user_account_model.dart';
import '../models/account_activity_model.dart';
import '../rules/completion_rules.dart';
import '../database/local_database.dart';
import '../sync/sync_service.dart';
import '../theme/institutional_theme.dart';

class AppState extends ChangeNotifier {
  static const _uuid = Uuid();

  Meeting? _activeMeeting;
  Meeting? _lastDeletedMeeting;
  List<TaskItem> _lastDeletedTasks = [];
  List<ActivityLog> _lastDeletedLogs = [];
  final List<Meeting> _meetings = [];
  final List<TaskItem> _tasks = [];
  final List<Member> _members = [];
  final List<ActivityLog> _activityLogs = [];
  List<ConnectedDevice> _connectedDevices = [];
  List<UserAccount> _accounts = [];
  List<AccountActivity> _accountActivities = [];
  AppSettings _settings = AppSettings();
  int _selectedNavIndex = 0;
  String _taskFilter = 'ALL'; // 'ALL', 'PENDING', 'IN_PROGRESS', 'COMPLETED', 'ELIMINATED'

  bool _isAuthenticated = false;
  UserAccount? _currentAccount;
  String? _authToken;

  // Saved Login Credentials (persisted per device for quick re-login)
  bool _rememberLoginCredentials = true;
  String _savedLoginIdentifier = '';
  String _savedLoginPasscode = '';
  List<Map<String, String>> _savedLoginAccounts = [];

  // Getters
  Meeting? get activeMeeting => _activeMeeting;
  Meeting? get lastDeletedMeeting => _lastDeletedMeeting;
  bool get canUndoDeleteLastMeeting => _lastDeletedMeeting != null;
  Meeting? get lastMeeting {
    if (_meetings.isEmpty) return null;
    final sorted = [..._meetings]
      ..sort((a, b) {
        final c = b.createdAt.compareTo(a.createdAt);
        return c != 0 ? c : b.meetingDate.compareTo(a.meetingDate);
      });
    return sorted.first;
  }
  List<Meeting> get meetings => List.unmodifiable(_meetings);
  List<TaskItem> get tasks => List.unmodifiable(_tasks);
  List<Member> get members => List.unmodifiable(_members);
  List<Member> get activeMembers => List.unmodifiable(_members.where((m) => m.isActive));
  List<Member> get pastMembers => List.unmodifiable(_members.where((m) => !m.isActive));
  List<ActivityLog> get activityLogs => List.unmodifiable(_activityLogs);
  List<ConnectedDevice> get connectedDevices => List.unmodifiable(_connectedDevices);
  List<UserAccount> get accounts => List.unmodifiable(_accounts);
  List<AccountActivity> get accountActivities => List.unmodifiable(_accountActivities);
  AppSettings get settings => _settings;
  int get selectedNavIndex => _selectedNavIndex;
  String get taskFilter => _taskFilter;

  bool get isAuthenticated => _isAuthenticated;
  UserAccount? get currentAccount => _currentAccount;
  String? get authToken => _authToken;
  bool get isAdmin => (_currentAccount?.isAdmin ?? (_settings.userRole.toUpperCase() == 'ADMIN'));
  String get currentUserEmail => _currentAccount?.email ?? 'admin@institution.gov';

  bool get rememberLoginCredentials => _rememberLoginCredentials;
  String get savedLoginIdentifier => _savedLoginIdentifier;
  String get savedLoginPasscode => _savedLoginPasscode;
  List<Map<String, String>> get savedLoginAccounts => List.unmodifiable(_savedLoginAccounts);

  final bool _skipSessionRestoreForTest;

  AppState({bool initialAuthenticatedForTest = false})
      : _skipSessionRestoreForTest = initialAuthenticatedForTest {
    _isAuthenticated = initialAuthenticatedForTest;
    _initSeedData();
    _ensureDefaultOfflineAdminAccount();
    initDatabase();
  }

  void _ensureDefaultOfflineAdminAccount() {
    if (_accounts.every((a) => !a.isAdmin)) {
      _accounts.add(
        UserAccount(
          id: 'usr-admin-001',
          email: 'admin@institution.gov',
          username: 'admin',
          name: 'Director Arthur Pendelton',
          role: 'ADMIN',
          isActive: true,
          offlinePasswordHash: UserAccount.hashPasswordOffline('admin@institution.gov', 'Admin@123'),
        ),
      );
    }
  }

  String _resolveInitialServerUrl() {
    if (kIsWeb &&
        Uri.base.scheme.startsWith('http') &&
        Uri.base.host.isNotEmpty &&
        Uri.base.host != 'localhost' &&
        Uri.base.host != '127.0.0.1') {
      return Uri.base.origin;
    }
    return AppSettings.defaultProductionServerUrl;
  }

  Future<void> initDatabase() async {
    try {
      await LocalDatabase.instance.init();

      // One-time clean docket reset: keeps all member data, accounts, & settings intact
      if (LocalDatabase.instance.getMetadata('fresh_start_2026_11_28') != '1') {
        LocalDatabase.instance.clearDocketKeepMembers();
        LocalDatabase.instance.setMetadata('fresh_start_2026_11_28', '1');
        _meetings.clear();
        _tasks.clear();
        _activityLogs.clear();
        _activeMeeting = null;
      }

      // One-time purge of past audit records prior to 2026-12-08 while keeping 2026-12-08+ meetings/tasks
      if (LocalDatabase.instance.getMetadata('remove_past_audit_before_2026_12_08') != '1') {
        LocalDatabase.instance.purgePastAuditBefore('2026-12-08T00:00:00.000Z');
        LocalDatabase.instance.setMetadata('remove_past_audit_before_2026_12_08', '1');
      }

      final persistentDeviceId = LocalDatabase.instance.getOrCreateDeviceId();
      final savedSettings = LocalDatabase.instance.loadSettings();
      if (savedSettings != null) {
        _settings = savedSettings.deviceId == 'dev-win-01'
            ? savedSettings.copyWith(deviceId: persistentDeviceId)
            : savedSettings;
      } else {
        _settings = _settings.copyWith(
          serverUrl: _resolveInitialServerUrl(),
          deviceId: persistentDeviceId,
        );
        LocalDatabase.instance.saveSettings(_settings);
      }
      _settings = _normalizeLegacyHeader(_settings);
      LocalDatabase.instance.saveSettings(_settings);
      InstitutionalTheme.applySettings(_settings);
      _loadSavedLoginCredentials();
      if (!_skipSessionRestoreForTest) {
        _restorePersistedAuthSession();
      }

      final dbMembers = LocalDatabase.instance.getMembers();
      final dbMeetings = LocalDatabase.instance.getMeetings();
      final dbTasks = LocalDatabase.instance.getTasks();
      final dbLogs = LocalDatabase.instance.getActivityLogs();

      if (dbMembers.isNotEmpty || dbMeetings.isNotEmpty || dbTasks.isNotEmpty) {
        _members
          ..clear()
          ..addAll(dbMembers);
        _meetings
          ..clear()
          ..addAll(dbMeetings);
        _tasks
          ..clear()
          ..addAll(dbTasks);
        _activityLogs
          ..clear()
          ..addAll(dbLogs);
        _activeMeeting = _meetings.cast<Meeting?>().firstWhere(
              (m) => m?.status == 'In Progress',
              orElse: () => null,
            );
      } else {
        for (final m in _members) {
          LocalDatabase.instance.insertMember(m, enqueueOutbox: false);
        }
        for (final meet in _meetings) {
          LocalDatabase.instance.insertMeeting(meet, enqueueOutbox: false);
        }
        for (final t in _tasks) {
          LocalDatabase.instance.insertTask(t, enqueueOutbox: false);
        }
        for (final a in _activityLogs) {
          LocalDatabase.instance.insertActivityLog(a, enqueueOutbox: false);
        }
      }

      final savedAccounts = LocalDatabase.instance.loadAccounts();
      if (savedAccounts.isNotEmpty) {
        _accounts = savedAccounts;
      } else {
        _ensureDefaultOfflineAdminAccount();
        LocalDatabase.instance.saveAccounts(_accounts);
      }

      final savedAccountActivities = LocalDatabase.instance.loadAccountActivities();
      if (savedAccountActivities.isNotEmpty) {
        final cutoff = DateTime.utc(2026, 12, 8);
        _accountActivities = savedAccountActivities.where((a) => !a.timestamp.toUtc().isBefore(cutoff)).toList();
        if (_accountActivities.length != savedAccountActivities.length) {
          LocalDatabase.instance.saveAccountActivities(_accountActivities);
        }
      }

      _loadSavedDeletedMeetingBundle();

      _configureSyncService();
      SyncService.instance.startPeriodicSync();
      SyncService.instance.fetchServerSettings();
      SyncService.instance.sync();
      if (_isAuthenticated && isAdmin) {
        refreshAdminAccountsAndActivities();
        refreshLastDeletedMeeting();
      }
      notifyListeners();
    } catch (e) {
      debugPrint('LocalDatabase init fallback: $e');
    }
  }

  void _configureSyncService() {
    final platform = LocalDatabase.instance.getPlatformLabel();
    SyncService.instance.configure(
      serverBaseUrl: _settings.serverUrl,
      deviceId: _settings.deviceId,
      deviceName: '$platform Client (${_settings.deviceId})',
      platform: platform,
      userName: _settings.currentUserName,
      userRole: _settings.userRole,
      authToken: _authToken,
      onDataChangedCallback: _reloadFromDatabase,
      onDevicesUpdatedCallback: _onDevicesUpdated,
      onSettingsUpdatedCallback: _onServerSettingsUpdated,
    );
  }

  void _loadSavedLoginCredentials() {
    if (!LocalDatabase.instance.isReady) return;
    final raw = LocalDatabase.instance.getMetadata('saved_login_credentials_json');
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _rememberLoginCredentials = decoded['remember'] != false;
      _savedLoginIdentifier = (decoded['identifier'] as String?) ?? '';
      _savedLoginPasscode = (decoded['passcode'] as String?) ?? '';
      final list = (decoded['accounts'] as List?) ?? [];
      _savedLoginAccounts = list
          .whereType<Map>()
          .map((m) => {
                'identifier': (m['identifier']?.toString() ?? ''),
                'passcode': (m['passcode']?.toString() ?? ''),
                'label': (m['label']?.toString() ?? m['identifier']?.toString() ?? ''),
              })
          .where((m) => m['identifier']!.isNotEmpty)
          .toList();
    } catch (_) {}
  }

  void _persistSavedLoginCredentials() {
    if (!LocalDatabase.instance.isReady) return;
    LocalDatabase.instance.setMetadata(
      'saved_login_credentials_json',
      jsonEncode({
        'remember': _rememberLoginCredentials,
        'identifier': _savedLoginIdentifier,
        'passcode': _savedLoginPasscode,
        'accounts': _savedLoginAccounts,
      }),
    );
  }

  void setRememberLoginCredentials(bool remember) {
    _rememberLoginCredentials = remember;
    if (!remember) {
      _savedLoginIdentifier = '';
      _savedLoginPasscode = '';
    }
    _persistSavedLoginCredentials();
    notifyListeners();
  }

  void removeSavedLoginAccount(String identifier) {
    final target = identifier.trim().toLowerCase();
    _savedLoginAccounts.removeWhere((m) => (m['identifier'] ?? '').toLowerCase() == target);
    if (_savedLoginIdentifier.trim().toLowerCase() == target) {
      _savedLoginIdentifier = _savedLoginAccounts.isNotEmpty ? _savedLoginAccounts.first['identifier']! : '';
      _savedLoginPasscode = _savedLoginAccounts.isNotEmpty ? _savedLoginAccounts.first['passcode']! : '';
    }
    _persistSavedLoginCredentials();
    notifyListeners();
  }

  void _handleRememberCredentialsOnSuccess({
    required String rawIdentifier,
    required String password,
    required String accountLabel,
    required bool remember,
  }) {
    _rememberLoginCredentials = remember;
    final clean = rawIdentifier.trim();
    if (remember) {
      _savedLoginIdentifier = clean;
      _savedLoginPasscode = password;
      _savedLoginAccounts.removeWhere((m) => (m['identifier'] ?? '').toLowerCase() == clean.toLowerCase());
      _savedLoginAccounts.insert(0, {
        'identifier': clean,
        'passcode': password,
        'label': accountLabel,
      });
      if (_savedLoginAccounts.length > 6) {
        _savedLoginAccounts = _savedLoginAccounts.sublist(0, 6);
      }
    } else {
      _savedLoginAccounts.removeWhere((m) => (m['identifier'] ?? '').toLowerCase() == clean.toLowerCase());
      _savedLoginIdentifier = '';
      _savedLoginPasscode = '';
    }
    _persistSavedLoginCredentials();
  }

  static AppSettings _normalizeLegacyHeader(AppSettings s) {
    final legacyName = s.organizationName.trim().toUpperCase() == 'INSTITUTIONAL STEERING COMMITTEE';
    final legacySub = s.organizationSubtitle.trim() == 'Office of the Secretariat & Executive Council';
    if (!legacyName && !legacySub) return s;
    return s.copyWith(
      organizationName: legacyName ? 'NOON INSTITUTE MANAGEMENT COMMITTEE' : s.organizationName,
      organizationSubtitle: legacySub ? '' : s.organizationSubtitle,
    );
  }

  void _persistAuthSession() {
    if (!LocalDatabase.instance.isReady) return;
    if (_isAuthenticated && _currentAccount != null) {
      LocalDatabase.instance.setMetadata(
        'active_auth_session_json',
        jsonEncode({
          'token': _authToken,
          'account': _currentAccount!.toJson(),
        }),
      );
    } else {
      LocalDatabase.instance.setMetadata('active_auth_session_json', '');
    }
  }

  void _restorePersistedAuthSession() {
    if (!LocalDatabase.instance.isReady) return;
    final raw = LocalDatabase.instance.getMetadata('active_auth_session_json');
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (decoded['account'] is Map) {
        final account = UserAccount.fromJson(Map<String, dynamic>.from(decoded['account'] as Map));
        if (account.isActive) {
          _authToken = decoded['token'] as String?;
          _currentAccount = account;
          _isAuthenticated = true;
          final uiRole = account.isAdmin ? 'Admin' : 'Secretary';
          _settings = _settings.copyWith(
            userRole: uiRole,
            currentUserName: account.name,
            currentUserId: account.id,
          );
        }
      }
    } catch (_) {}
  }

  bool _hasCustomLocalBranding(AppSettings s) {
    return (s.letterheadBase64 != null && s.letterheadBase64!.isNotEmpty) ||
        s.primaryColorHex.toUpperCase() != '#1F3A5F' ||
        s.accentColorHex.toUpperCase() != '#B8923A' ||
        s.organizationName != 'NOON INSTITUTE MANAGEMENT COMMITTEE' ||
        s.organizationSubtitle != '';
  }

  void _onServerSettingsUpdated(Map<String, dynamic> data) {
    CompletionRuleMode? serverRule;
    final rawRule = data['completion_rule']?.toString();
    if (rawRule == 'ModeB_Relaxed') {
      serverRule = CompletionRuleMode.relaxed;
    } else if (rawRule == 'ModeA_Strict') {
      serverRule = CompletionRuleMode.strict;
    }

    final brandingConfigured = data['branding_configured'] == true;
    final rawBranding = data['branding'];
    final localHasLetterhead = _settings.letterheadBase64 != null && _settings.letterheadBase64!.isNotEmpty;

    if (brandingConfigured && rawBranding is Map) {
      final b = Map<String, dynamic>.from(rawBranding);
      final lhBase64 = b['letterhead_base64'] as String?;
      final serverHasLetterhead = lhBase64 != null && lhBase64.isNotEmpty;
      final explicitlyRemovedOnServer = b['letterhead_explicitly_removed'] == true;

      // Non-destructive guard: if THIS browser already holds the custom letterhead image
      // and the server currently has null letterhead (not explicitly removed), upload ours!
      if (localHasLetterhead && !serverHasLetterhead && !explicitlyRemovedOnServer) {
        if (_isAuthenticated && isAdmin && _authToken != null) {
          SyncService.instance.pushServerBranding(_settings);
        } else {
          SyncService.instance.seedInitialServerBranding(_settings);
        }
        return;
      }

      final updated = _settings.copyWith(
        completionRule: serverRule ?? _settings.completionRule,
        enableLetterhead: b['enable_letterhead'] == true,
        letterheadBase64: lhBase64,
        clearLetterhead: !serverHasLetterhead,
        letterheadAlignment: (b['letterhead_alignment'] as String?) ?? _settings.letterheadAlignment,
        letterheadHeight: (b['letterhead_height'] as num?)?.toDouble() ?? _settings.letterheadHeight,
        organizationName: (b['organization_name'] as String?) ?? _settings.organizationName,
        organizationSubtitle: (b['organization_subtitle'] as String?) ?? _settings.organizationSubtitle,
        primaryColorHex: (b['primary_color_hex'] as String?) ?? _settings.primaryColorHex,
        accentColorHex: (b['accent_color_hex'] as String?) ?? _settings.accentColorHex,
        themePaletteName: (b['theme_palette_name'] as String?) ?? _settings.themePaletteName,
      );

      final changed = updated.primaryColorHex != _settings.primaryColorHex ||
          updated.accentColorHex != _settings.accentColorHex ||
          updated.themePaletteName != _settings.themePaletteName ||
          updated.enableLetterhead != _settings.enableLetterhead ||
          updated.letterheadBase64 != _settings.letterheadBase64 ||
          updated.letterheadAlignment != _settings.letterheadAlignment ||
          updated.letterheadHeight != _settings.letterheadHeight ||
          updated.organizationName != _settings.organizationName ||
          updated.organizationSubtitle != _settings.organizationSubtitle ||
          updated.completionRule != _settings.completionRule;

      final normalized = _normalizeLegacyHeader(updated);
      final changedAfterNormalize = changed ||
          normalized.organizationName != _settings.organizationName ||
          normalized.organizationSubtitle != _settings.organizationSubtitle;
      if (normalized.organizationName != updated.organizationName ||
          normalized.organizationSubtitle != updated.organizationSubtitle) {
        if (_isAuthenticated && isAdmin && _authToken != null) {
          SyncService.instance.pushServerBranding(normalized);
        }
      }
      if (changedAfterNormalize) {
        _settings = normalized;
        InstitutionalTheme.applySettings(_settings);
        if (LocalDatabase.instance.isReady) {
          LocalDatabase.instance.saveSettings(_settings);
        }
        notifyListeners();
      }
    } else {
      if (serverRule != null && serverRule != _settings.completionRule) {
        _settings = _settings.copyWith(completionRule: serverRule);
        if (LocalDatabase.instance.isReady) {
          LocalDatabase.instance.saveSettings(_settings);
        }
        notifyListeners();
      }
      // Auto-seed server branding whenever this browser already has custom local theme/letterhead
      if (_hasCustomLocalBranding(_settings)) {
        if (_isAuthenticated && isAdmin && _authToken != null) {
          SyncService.instance.pushServerBranding(_settings);
        } else {
          SyncService.instance.seedInitialServerBranding(_settings);
        }
      }
    }
  }

  /// Authenticates user by Email or Username + Password (Online first, Offline cache fallback)
  Future<String?> signIn(String identifier, String password, {bool? rememberCredentials}) async {
    final cleanId = identifier.trim().toLowerCase();
    if (cleanId.isEmpty || password.isEmpty) {
      return 'Please enter both Email/Username and Password.';
    }
    final shouldRemember = rememberCredentials ?? _rememberLoginCredentials;

    _configureSyncService();
    final onlineResult = await SyncService.instance.loginWithPassword(cleanId, password);

    if (onlineResult.success && onlineResult.user != null) {
      final account = onlineResult.user!;
      _authToken = onlineResult.token;
      _applySignedInAccount(account);
      _upsertLocalAccountCache(account);
      _handleRememberCredentialsOnSuccess(
        rawIdentifier: identifier.trim(),
        password: password,
        accountLabel: '${account.name} (${account.email})',
        remember: shouldRemember,
      );
      _recordLocalAccountActivity(
        actionType: 'LOGIN_SUCCESS',
        targetInfo: account.email,
        details: '${account.name} signed in via ${_platformLabel()}.',
      );
      _configureSyncService();
      SyncService.instance.sync();
      if (account.isAdmin) {
        if (_hasCustomLocalBranding(_settings)) {
          SyncService.instance.pushServerBranding(_settings);
        }
        refreshAdminAccountsAndActivities();
        refreshLastDeletedMeeting();
      }
      _persistAuthSession();
      notifyListeners();
      return null;
    }

    if (!onlineResult.networkUnavailable) {
      _recordLocalAccountActivity(
        actionType: 'LOGIN_FAILED',
        targetInfo: cleanId,
        details: onlineResult.errorMessage ?? 'Invalid credentials.',
        overrideActorEmail: cleanId,
        overrideActorName: cleanId,
        overrideActorRole: 'UNKNOWN',
      );
      return onlineResult.errorMessage ?? 'Invalid credentials.';
    }

    // Offline Fallback Check against locally cached institutional accounts
    UserAccount? localMatch;
    for (final acc in _accounts) {
      if (acc.email.toLowerCase() == cleanId || acc.username.toLowerCase() == cleanId) {
        localMatch = acc;
        break;
      }
    }

    if (localMatch == null) {
      _recordLocalAccountActivity(
        actionType: 'LOGIN_FAILED',
        targetInfo: cleanId,
        details: 'Offline login rejected: account not cached on this device.',
        overrideActorEmail: cleanId,
        overrideActorName: cleanId,
        overrideActorRole: 'UNKNOWN',
      );
      return 'Account not found locally. Please connect to the internet for initial sign-in.';
    }

    if (!localMatch.isActive) {
      return 'This account has been deactivated by the Administrator.';
    }

    if (!localMatch.verifyPasswordOffline(password)) {
      _recordLocalAccountActivity(
        actionType: 'LOGIN_FAILED',
        targetInfo: localMatch.email,
        details: 'Offline login rejected: incorrect password.',
        overrideActorEmail: localMatch.email,
        overrideActorName: localMatch.name,
        overrideActorRole: localMatch.role,
      );
      return 'Invalid password.';
    }

    _applySignedInAccount(localMatch);
    _handleRememberCredentialsOnSuccess(
      rawIdentifier: identifier.trim(),
      password: password,
      accountLabel: '${localMatch.name} (${localMatch.email})',
      remember: shouldRemember,
    );
    _recordLocalAccountActivity(
      actionType: 'LOGIN_SUCCESS',
      targetInfo: localMatch.email,
      details: '${localMatch.name} signed in (offline registry).',
    );
    _configureSyncService();
    _persistAuthSession();
    notifyListeners();
    return null;
  }

  void _applySignedInAccount(UserAccount account) {
    _currentAccount = account;
    _isAuthenticated = true;
    final uiRole = account.isAdmin ? 'Admin' : 'Secretary';
    _settings = _settings.copyWith(
      userRole: uiRole,
      currentUserName: account.name,
      currentUserId: account.id,
    );
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.saveSettings(_settings);
    }
    if (!account.isAdmin && (_selectedNavIndex == 9 || _selectedNavIndex == 10)) {
      _selectedNavIndex = 0;
    }
  }

  Future<void> signOut() async {
    if (_isAuthenticated) {
      _recordLocalAccountActivity(
        actionType: 'LOGOUT',
        targetInfo: currentUserEmail,
        details: '${_settings.currentUserName} signed out.',
      );
    }
    _isAuthenticated = false;
    _currentAccount = null;
    _authToken = null;
    _selectedNavIndex = 0;
    _persistAuthSession();
    _configureSyncService();
    notifyListeners();
  }

  String _platformLabel() => LocalDatabase.instance.isReady
      ? LocalDatabase.instance.getPlatformLabel()
      : (kIsWeb ? 'Web' : 'Desktop');

  void _upsertLocalAccountCache(UserAccount account) {
    final idx = _accounts.indexWhere(
      (a) => a.id == account.id || a.email.toLowerCase() == account.email.toLowerCase(),
    );
    if (idx != -1) {
      _accounts[idx] = account.copyWith(
        offlinePasswordHash: account.offlinePasswordHash ?? _accounts[idx].offlinePasswordHash,
      );
    } else {
      _accounts.add(account);
    }
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.saveAccounts(_accounts);
    }
  }

  void _recordLocalAccountActivity({
    required String actionType,
    String targetInfo = '',
    String details = '',
    String? overrideActorEmail,
    String? overrideActorName,
    String? overrideActorRole,
  }) {
    final entry = AccountActivity(
      id: _uuid.v4(),
      actorUserId: _currentAccount?.id ?? _settings.currentUserId,
      actorEmail: overrideActorEmail ?? currentUserEmail,
      actorName: overrideActorName ?? _settings.currentUserName,
      actorRole: overrideActorRole ?? (isAdmin ? 'ADMIN' : 'MEMBER'),
      actionType: actionType,
      targetInfo: targetInfo,
      details: details,
      deviceId: _settings.deviceId,
      platform: _platformLabel(),
      ipAddress: 'local',
      timestamp: DateTime.now(),
    );
    _accountActivities.insert(0, entry);
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.saveAccountActivities(_accountActivities);
    }
    if (_authToken != null) {
      SyncService.instance.postAccountActivity(
        actionType: actionType,
        targetInfo: targetInfo,
        details: details,
      );
    }
  }

  Future<void> refreshAdminAccountsAndActivities() async {
    if (!isAdmin) return;
    final remoteAccounts = await SyncService.instance.fetchAccounts();
    if (remoteAccounts.isNotEmpty) {
      for (final r in remoteAccounts) {
        _upsertLocalAccountCache(r);
      }
    }
    final remoteActivities = await SyncService.instance.fetchAccountActivities();
    if (remoteActivities.isNotEmpty) {
      final existingIds = remoteActivities.map((e) => e.id).toSet();
      final localOnly = _accountActivities.where((a) => !existingIds.contains(a.id)).toList();
      _accountActivities = [...remoteActivities, ...localOnly]
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      if (LocalDatabase.instance.isReady) {
        LocalDatabase.instance.saveAccountActivities(_accountActivities);
      }
    }
    notifyListeners();
  }

  /// Admin Only: Create or update Member account while enrolling/editing a member
  Future<String?> enrollOrUpdateMemberAccount({
    Member? existingMember,
    required String name,
    required String email,
    String? username,
    required String designation,
    String? password,
  }) async {
    if (!isAdmin) {
      return 'Unauthorized: Only the Admin account can create or modify member login accounts.';
    }
    final cleanEmail = email.trim().toLowerCase();
    final cleanName = name.trim();
    if (cleanName.isEmpty) return 'Member name is required.';

    Member savedMember;
    if (existingMember == null) {
      savedMember = addMember(
        name: cleanName,
        email: cleanEmail,
        designation: designation.trim().isEmpty ? 'Member' : designation.trim(),
      );
    } else {
      savedMember = existingMember.copyWith(
        name: cleanName,
        email: cleanEmail,
        designation: designation.trim().isEmpty ? 'Member' : designation.trim(),
      );
      updateMember(savedMember);
    }

    if (cleanEmail.isNotEmpty && password != null && password.trim().isNotEmpty) {
      final cleanPw = password.trim();
      final cleanUsername = (username != null && username.trim().isNotEmpty)
          ? username.trim().toLowerCase()
          : (cleanEmail.contains('@') ? cleanEmail.split('@').first : cleanEmail);

      final localAcc = UserAccount(
        id: 'usr-${savedMember.id}',
        email: cleanEmail,
        username: cleanUsername,
        name: cleanName,
        role: 'SECRETARY',
        memberId: savedMember.id,
        isActive: savedMember.isActive,
        offlinePasswordHash: UserAccount.hashPasswordOffline(cleanEmail, cleanPw),
      );
      _upsertLocalAccountCache(localAcc);

      _recordLocalAccountActivity(
        actionType: existingMember == null ? 'MEMBER_ENROLLED' : 'PASSWORD_CHANGED',
        targetInfo: cleanEmail,
        details: existingMember == null
            ? 'Admin enrolled $cleanName ($cleanEmail) with login account.'
            : 'Admin updated account credentials for $cleanName ($cleanEmail).',
      );

      final err = await SyncService.instance.upsertMemberAccount(
        email: cleanEmail,
        username: cleanUsername,
        name: cleanName,
        password: cleanPw,
        memberId: savedMember.id,
      );
      await refreshAdminAccountsAndActivities();
      return err;
    }

    return null;
  }

  /// Admin Only: Change Admin password
  Future<String?> changeAdminPassword(String newPassword) async {
    if (!isAdmin) {
      return 'Unauthorized: Only the Admin can change the Admin password.';
    }
    if (newPassword.trim().length < 4) {
      return 'Password must be at least 4 characters.';
    }
    final cleanPw = newPassword.trim();
    final adminEmail = currentUserEmail;

    final adminIdx = _accounts.indexWhere((a) => a.isAdmin);
    if (adminIdx != -1) {
      final old = _accounts[adminIdx];
      _accounts[adminIdx] = old.copyWith(
        offlinePasswordHash: UserAccount.hashPasswordOffline(old.email, cleanPw),
        updatedAt: DateTime.now(),
      );
    } else {
      _accounts.add(
        UserAccount(
          id: _currentAccount?.id ?? 'usr-admin-001',
          email: adminEmail,
          username: 'admin',
          name: _settings.currentUserName,
          role: 'ADMIN',
          offlinePasswordHash: UserAccount.hashPasswordOffline(adminEmail, cleanPw),
        ),
      );
    }
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.saveAccounts(_accounts);
    }

    _recordLocalAccountActivity(
      actionType: 'PASSWORD_CHANGED',
      targetInfo: adminEmail,
      details: 'Admin updated Administrator account password.',
    );

    final err = await SyncService.instance.updateAdminPassword(cleanPw);
    await refreshAdminAccountsAndActivities();
    notifyListeners();
    return err;
  }

  /// Admin Only: Change any Member's account password
  Future<String?> changeMemberPassword({
    required Member member,
    required String newPassword,
  }) async {
    if (!isAdmin) {
      return 'Unauthorized: Only the Admin can change member account passwords.';
    }
    if (newPassword.trim().length < 4) {
      return 'Password must be at least 4 characters.';
    }
    if (member.email.trim().isEmpty) {
      return 'This member has no login email defined yet. Edit the member to assign an email first.';
    }
    final cleanPw = newPassword.trim();
    final cleanEmail = member.email.trim().toLowerCase();

    final idx = _accounts.indexWhere(
      (a) => a.memberId == member.id || a.email.toLowerCase() == cleanEmail,
    );
    String targetId = member.id;
    if (idx != -1) {
      targetId = _accounts[idx].id;
      _accounts[idx] = _accounts[idx].copyWith(
        offlinePasswordHash: UserAccount.hashPasswordOffline(cleanEmail, cleanPw),
        updatedAt: DateTime.now(),
      );
    } else {
      final acc = UserAccount(
        id: 'usr-${member.id}',
        email: cleanEmail,
        username: cleanEmail.contains('@') ? cleanEmail.split('@').first : cleanEmail,
        name: member.name,
        role: 'SECRETARY',
        memberId: member.id,
        isActive: member.isActive,
        offlinePasswordHash: UserAccount.hashPasswordOffline(cleanEmail, cleanPw),
      );
      _accounts.add(acc);
    }
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.saveAccounts(_accounts);
    }

    _recordLocalAccountActivity(
      actionType: 'PASSWORD_CHANGED',
      targetInfo: cleanEmail,
      details: 'Admin updated password for member ${member.name} ($cleanEmail).',
    );

    // Ensure account exists or update password on server
    String? err = await SyncService.instance.updateAccountPassword(
      accountOrMemberId: targetId,
      newPassword: cleanPw,
    );
    if (err != null && err.toLowerCase().contains('not found')) {
      err = await SyncService.instance.upsertMemberAccount(
        email: cleanEmail,
        name: member.name,
        password: cleanPw,
        memberId: member.id,
      );
    }
    await refreshAdminAccountsAndActivities();
    notifyListeners();
    return err;
  }

  /// Admin Only: Remove all past/active meetings, tasks, and task activity logs while preserving all members
  Future<String?> resetDocketKeepMembers() async {
    if (!isAdmin) {
      return 'Unauthorized: Only the Admin can reset meetings and tasks.';
    }
    _meetings.clear();
    _tasks.clear();
    _activityLogs.clear();
    _activeMeeting = null;
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.clearDocketKeepMembers();
    }
    _recordLocalAccountActivity(
      actionType: 'DOCKET_RESET',
      targetInfo: 'meetings, tasks, activity_logs',
      details: 'Admin cleared meetings and tasks for a fresh start (member data preserved).',
    );
    final err = await SyncService.instance.resetServerDocketKeepMembers();
    notifyListeners();
    return err;
  }

  /// Admin Only: Delete the most recently convened/last meeting and its tasks/logs
  Future<String?> deleteLastMeeting() async {
    if (!isAdmin) {
      return 'Unauthorized: Only the Admin account can delete the last meeting.';
    }
    final target = lastMeeting;
    if (target == null) {
      return 'No meetings found to delete.';
    }

    final now = DateTime.now();
    final enqueueOffline = _authToken == null;

    final removedTasks = _tasks.where((t) => t.meetingId == target.id).toList();
    final removedLogs = _activityLogs.where((a) => a.meetingId == target.id).toList();

    _lastDeletedMeeting = target;
    _lastDeletedTasks = removedTasks;
    _lastDeletedLogs = removedLogs;
    _saveDeletedMeetingBundle();

    _meetings.removeWhere((m) => m.id == target.id);
    _tasks.removeWhere((t) => t.meetingId == target.id);
    _activityLogs.removeWhere((a) => a.meetingId == target.id);
    if (_activeMeeting?.id == target.id) {
      _activeMeeting = _meetings.cast<Meeting?>().firstWhere(
            (m) => m?.status == 'In Progress',
            orElse: () => null,
          );
    }

    if (LocalDatabase.instance.isReady) {
      for (final t in removedTasks) {
        LocalDatabase.instance.insertTask(
          t.copyWith(isDeleted: true, updatedAt: now, version: t.version + 1, deviceId: _settings.deviceId),
          enqueueOutbox: enqueueOffline,
        );
      }
      for (final a in removedLogs) {
        LocalDatabase.instance.insertActivityLog(
          a.copyWith(isDeleted: true, updatedAt: now, version: a.version + 1, deviceId: _settings.deviceId),
          enqueueOutbox: enqueueOffline,
        );
      }
      LocalDatabase.instance.insertMeeting(
        target.copyWith(isDeleted: true, updatedAt: now, version: target.version + 1, deviceId: _settings.deviceId),
        enqueueOutbox: enqueueOffline,
      );
    }

    _recordLocalAccountActivity(
      actionType: 'MEETING_DELETED',
      targetInfo: target.title.isNotEmpty ? target.title : target.id,
      details: 'Admin deleted last meeting "${target.title.isNotEmpty ? target.title : target.id}".',
    );

    final err = await SyncService.instance.deleteLastMeetingOnServer();
    notifyListeners();
    return err;
  }

  void _saveDeletedMeetingBundle() {
    if (!LocalDatabase.instance.isReady) return;
    if (_lastDeletedMeeting == null) {
      LocalDatabase.instance.setMetadata('last_deleted_meeting_bundle', '');
      return;
    }
    final payload = jsonEncode({
      'meeting': _lastDeletedMeeting!.toJson(),
      'tasks': _lastDeletedTasks.map((t) => t.toJson()).toList(),
      'logs': _lastDeletedLogs.map((l) => l.toJson()).toList(),
    });
    LocalDatabase.instance.setMetadata('last_deleted_meeting_bundle', payload);
  }

  void _loadSavedDeletedMeetingBundle() {
    if (!LocalDatabase.instance.isReady) return;
    final raw = LocalDatabase.instance.getMetadata('last_deleted_meeting_bundle');
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['meeting'] != null) {
        final m = Meeting.fromJson(Map<String, dynamic>.from(data['meeting'] as Map));
        if (!_meetings.any((existing) => existing.id == m.id)) {
          _lastDeletedMeeting = m;
          _lastDeletedTasks = ((data['tasks'] as List?) ?? [])
              .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          _lastDeletedLogs = ((data['logs'] as List?) ?? [])
              .map((e) => ActivityLog.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
    } catch (_) {}
  }

  Future<void> refreshLastDeletedMeeting() async {
    if (!isAdmin) return;
    final remoteDeleted = await SyncService.instance.fetchLastDeletedMeeting();
    if (remoteDeleted != null && !_meetings.any((m) => m.id == remoteDeleted.id)) {
      if (_lastDeletedMeeting?.id != remoteDeleted.id) {
        _lastDeletedMeeting = remoteDeleted;
        _lastDeletedTasks = [];
        _lastDeletedLogs = [];
      }
      notifyListeners();
    } else if (remoteDeleted == null && _authToken != null && _lastDeletedTasks.isEmpty) {
      _lastDeletedMeeting = null;
      notifyListeners();
    }
  }

  /// Admin Only: Undo / restore the last deleted meeting and its tasks & logs
  Future<String?> undoDeleteLastMeeting() async {
    if (!isAdmin) {
      return 'Unauthorized: Only the Admin account can restore a deleted meeting.';
    }
    if (_lastDeletedMeeting == null && _authToken == null) {
      return 'No deleted meeting available to restore.';
    }

    final now = DateTime.now();
    final enqueueOffline = _authToken == null;
    final localTarget = _lastDeletedMeeting;

    if (localTarget != null) {
      final restoredMeet = localTarget.copyWith(
        isDeleted: false,
        updatedAt: now,
        version: localTarget.version + 1,
        deviceId: _settings.deviceId,
      );
      if (!_meetings.any((m) => m.id == restoredMeet.id)) {
        _meetings.insert(0, restoredMeet);
      }
      if (restoredMeet.status == 'In Progress' && _activeMeeting == null) {
        _activeMeeting = restoredMeet;
      }

      final restoredTasks = _lastDeletedTasks
          .map((t) => t.copyWith(isDeleted: false, updatedAt: now, version: t.version + 1, deviceId: _settings.deviceId))
          .toList();
      for (final rt in restoredTasks) {
        if (!_tasks.any((t) => t.id == rt.id)) {
          _tasks.add(rt);
        }
      }

      final restoredLogs = _lastDeletedLogs
          .map((l) => l.copyWith(isDeleted: false, updatedAt: now, version: l.version + 1, deviceId: _settings.deviceId))
          .toList();
      for (final rl in restoredLogs) {
        if (!_activityLogs.any((a) => a.id == rl.id)) {
          _activityLogs.insert(0, rl);
        }
      }

      if (LocalDatabase.instance.isReady) {
        LocalDatabase.instance.insertMeeting(restoredMeet, enqueueOutbox: enqueueOffline);
        for (final rt in restoredTasks) {
          LocalDatabase.instance.insertTask(rt, enqueueOutbox: enqueueOffline);
        }
        for (final rl in restoredLogs) {
          LocalDatabase.instance.insertActivityLog(rl, enqueueOutbox: enqueueOffline);
        }
      }
    }

    String? err;
    if (_authToken != null) {
      err = await SyncService.instance.undoDeleteLastMeetingOnServer();
      await SyncService.instance.sync();
    }

    _recordLocalAccountActivity(
      actionType: 'MEETING_RESTORED',
      targetInfo: localTarget?.title ?? 'Last Meeting',
      details: 'Admin restored last deleted meeting "${localTarget?.title ?? 'Last Meeting'}".',
    );

    _lastDeletedMeeting = null;
    _lastDeletedTasks = [];
    _lastDeletedLogs = [];
    _saveDeletedMeetingBundle();
    await refreshLastDeletedMeeting();
    notifyListeners();
    return err;
  }

  void _onDevicesUpdated(List<ConnectedDevice> devices) {
    _connectedDevices = devices;
    notifyListeners();
  }

  Future<void> refreshConnectedDevices() async {
    final devices = await SyncService.instance.fetchConnectedDevices();
    _connectedDevices = devices;
    notifyListeners();
  }

  void _reloadFromDatabase() {
    if (!LocalDatabase.instance.isReady) return;
    _members
      ..clear()
      ..addAll(LocalDatabase.instance.getMembers());
    _meetings
      ..clear()
      ..addAll(LocalDatabase.instance.getMeetings());
    _tasks
      ..clear()
      ..addAll(LocalDatabase.instance.getTasks());
    _activityLogs
      ..clear()
      ..addAll(LocalDatabase.instance.getActivityLogs());
    _activeMeeting = _meetings.cast<Meeting?>().firstWhere(
          (m) => m?.status == 'In Progress',
          orElse: () => null,
        );
    notifyListeners();
  }

  void setNavIndex(int index) {
    if (!isAdmin && (index == 9 || index == 10)) {
      _selectedNavIndex = 0;
    } else {
      _selectedNavIndex = index;
    }
    notifyListeners();
  }

  void setTaskFilter(String filter) {
    _taskFilter = filter;
    notifyListeners();
  }

  // Settings
  void updateCompletionRule(CompletionRuleMode mode) {
    updateSettings(_settings.copyWith(completionRule: mode));
  }

  void updateUserRole(String role) {
    updateSettings(_settings.copyWith(userRole: role));
  }

  void updateSettings(AppSettings newSettings, {bool explicitClearLetterhead = false}) {
    // Theme, organization header, letterhead, and completion rules are strictly Admin-only
    final effectiveSettings = isAdmin
        ? newSettings
        : newSettings.copyWith(
            completionRule: _settings.completionRule,
            enableLetterhead: _settings.enableLetterhead,
            letterheadBase64: _settings.letterheadBase64,
            clearLetterhead: _settings.letterheadBase64 == null,
            letterheadAlignment: _settings.letterheadAlignment,
            letterheadHeight: _settings.letterheadHeight,
            organizationName: _settings.organizationName,
            organizationSubtitle: _settings.organizationSubtitle,
            primaryColorHex: _settings.primaryColorHex,
            accentColorHex: _settings.accentColorHex,
            themePaletteName: _settings.themePaletteName,
          );

    final brandingOrRuleChanged = isAdmin &&
        (explicitClearLetterhead ||
            effectiveSettings.primaryColorHex != _settings.primaryColorHex ||
            effectiveSettings.accentColorHex != _settings.accentColorHex ||
            effectiveSettings.themePaletteName != _settings.themePaletteName ||
            effectiveSettings.enableLetterhead != _settings.enableLetterhead ||
            effectiveSettings.letterheadBase64 != _settings.letterheadBase64 ||
            effectiveSettings.letterheadAlignment != _settings.letterheadAlignment ||
            effectiveSettings.letterheadHeight != _settings.letterheadHeight ||
            effectiveSettings.organizationName != _settings.organizationName ||
            effectiveSettings.organizationSubtitle != _settings.organizationSubtitle ||
            effectiveSettings.completionRule != _settings.completionRule);

    _settings = effectiveSettings;
    InstitutionalTheme.applySettings(_settings);
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.saveSettings(_settings);
    }
    _configureSyncService();
    if (brandingOrRuleChanged) {
      SyncService.instance.pushServerBranding(_settings, explicitClearLetterhead: explicitClearLetterhead);
    }
    SyncService.instance.sync();
    notifyListeners();
  }

  Future<String?> syncAllAdminSettingsToCloud() async {
    if (!isAdmin) return 'Only Admin can publish global settings.';
    final err = await SyncService.instance.pushServerBranding(_settings);
    await SyncService.instance.sync();
    await refreshAdminAccountsAndActivities();
    await refreshConnectedDevices();
    await refreshLastDeletedMeeting();
    notifyListeners();
    return err;
  }

  void _persistMeeting(Meeting meeting) {
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.insertMeeting(meeting);
      SyncService.instance.scheduleImmediateSync();
    }
  }

  void _persistTask(TaskItem task) {
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.insertTask(task);
      SyncService.instance.scheduleImmediateSync();
    }
  }

  void _persistMember(Member member) {
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.insertMember(member);
      SyncService.instance.scheduleImmediateSync();
    }
  }

  // --- Meeting Operations ---
  static bool isPrincipalMember(Member m) =>
      m.designation.trim().toLowerCase().contains('principal');

  List<Member> get managementMembers =>
      List.unmodifiable(_members.where((m) => m.isActive && !isPrincipalMember(m)));

  List<Member> get principalMeetingEligibleMembers =>
      List.unmodifiable(_members.where((m) => m.isActive));

  List<Member> getMembersForMeetingType(String meetingType) {
    return meetingType.toUpperCase() == Meeting.typePrincipal
        ? principalMeetingEligibleMembers
        : managementMembers;
  }

  Meeting startMeeting(
    DateTime date, {
    String? title,
    List<String>? attendeeIds,
    String meetingType = Meeting.typeManagement,
  }) {
    final normalizedType = meetingType.toUpperCase() == Meeting.typePrincipal
        ? Meeting.typePrincipal
        : Meeting.typeManagement;
    final dateSlug =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final defaultTitle = normalizedType == Meeting.typePrincipal
        ? 'Meeting with Principal - $dateSlug'
        : 'Executive Session - $dateSlug';
    final eligible = getMembersForMeetingType(normalizedType).map((m) => m.id).toList();

    final meeting = Meeting(
      id: _uuid.v4(),
      meetingDate: date,
      title: (title != null && title.trim().isNotEmpty) ? title.trim() : defaultTitle,
      attendeeMemberIds: attendeeIds ?? eligible,
      status: 'In Progress',
      meetingType: normalizedType,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      deviceId: _settings.deviceId,
    );
    _activeMeeting = meeting;
    _meetings.insert(0, meeting);
    _selectedNavIndex = 0; // Go to Active Meeting
    _persistMeeting(meeting);
    notifyListeners();
    return meeting;
  }

  void endMeeting() {
    if (_activeMeeting != null) {
      final idx = _meetings.indexWhere((m) => m.id == _activeMeeting!.id);
      if (idx != -1) {
        _meetings[idx] = _activeMeeting!.copyWith(
          status: 'Adjourned',
          updatedAt: DateTime.now(),
          version: _activeMeeting!.version + 1,
          deviceId: _settings.deviceId,
        );
        _persistMeeting(_meetings[idx]);
      }
      _activeMeeting = null;
      notifyListeners();
    }
  }

  // --- Task Operations ---
  TaskItem? addMainTask({
    required String title,
    String? description,
    List<String>? assignedMemberIds,
    String? note,
    DateTime? originDate,
    DateTime? initiateDate,
    DateTime? deadline,
  }) {
    if (_activeMeeting == null) {
      return null; // Restricted to active meetings only
    }

    final entryTime = initiateDate ?? DateTime.now();
    final meetingId = _activeMeeting!.id;
    final meetingDate = originDate ?? _activeMeeting!.meetingDate;

    final task = TaskItem(
      id: _uuid.v4(),
      meetingId: meetingId,
      parentTaskId: null,
      title: title.trim(),
      description: description?.trim() ?? '',
      status: 'Pending',
      assignedMemberIds: assignedMemberIds ?? [],
      note: note?.trim() ?? '',
      originMeetingDate: meetingDate,
      deadline: deadline,
      orderIndex: _tasks.where((t) => t.isMainTask).length,
      createdAt: entryTime,
      updatedAt: DateTime.now(),
      deviceId: _settings.deviceId,
    );

    _tasks.add(task);
    _persistTask(task);

    // Record in activity log
    _logActivity(
      taskId: task.id,
      taskTitle: task.title,
      oldState: 'NEW',
      newState: 'Pending',
      note: deadline != null
          ? 'Task entered into docket with deadline ${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}'
          : 'Task formally recorded into docket during session',
      meetingId: meetingId,
    );

    notifyListeners();
    return task;
  }

  TaskItem? addSubtask({
    required String parentTaskId,
    required String title,
    String? description,
    List<String>? assignedMemberIds,
    String? note,
    DateTime? initiateDate,
    DateTime? deadline,
  }) {
    if (_activeMeeting == null) {
      return null; // Restricted to active meetings only
    }

    final entryTime = initiateDate ?? DateTime.now();
    final parent = _tasks.firstWhere((t) => t.id == parentTaskId);
    final meetingId = _activeMeeting!.id;

    final subtask = TaskItem(
      id: _uuid.v4(),
      meetingId: meetingId,
      parentTaskId: parentTaskId,
      title: title.trim(),
      description: description?.trim() ?? '',
      status: 'Pending',
      assignedMemberIds: assignedMemberIds ?? parent.assignedMemberIds,
      note: note?.trim() ?? '',
      originMeetingDate: parent.originMeetingDate,
      deadline: deadline,
      orderIndex: _tasks.where((t) => t.parentTaskId == parentTaskId).length,
      createdAt: entryTime,
      updatedAt: DateTime.now(),
      deviceId: _settings.deviceId,
    );

    _tasks.add(subtask);
    _persistTask(subtask);

    _logActivity(
      taskId: subtask.id,
      taskTitle: '${parent.title} > ${subtask.title}',
      oldState: 'NEW',
      newState: 'Pending',
      note: deadline != null
          ? 'Subtask entered with deadline ${deadline.year}-${deadline.month.toString().padLeft(2, '0')}-${deadline.day.toString().padLeft(2, '0')}'
          : 'Subtask initiated during session',
      meetingId: meetingId,
    );

    notifyListeners();
    return subtask;
  }

  /// Changes task state with completion rule validation.
  /// Enforces that an active meeting MUST be running.
  CompletionRuleValidationResult updateTaskStatus(
    String taskId,
    String newStatus, {
    bool forceOverride = false,
    String? overrideReason,
    bool allowWithoutActiveMeeting = false,
  }) {
    // Institutional Mandate: Tasks can only be changed or updated if a meeting is active
    if (_activeMeeting == null && !allowWithoutActiveMeeting) {
      return const CompletionRuleValidationResult(
        isAllowed: false,
        message: 'DOCKET MODIFICATION BLOCKED: Institutional governance mandates that task status and docket items can ONLY be modified while a formal meeting session is in progress. Please convene a meeting first.',
        canOverride: false,
      );
    }

    final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
    if (taskIndex == -1) {
      return const CompletionRuleValidationResult(isAllowed: false, message: 'Task not found');
    }

    final task = _tasks[taskIndex];
    if (task.status == newStatus) {
      return const CompletionRuleValidationResult(isAllowed: true);
    }

    // If changing a Main Task to "Completed", enforce completion rule!
    if (task.isMainTask && newStatus == 'Completed') {
      final subtasks = getSubtasks(taskId);
      final validation = CompletionRules.validateCompletion(
        mainTask: task,
        subtasks: subtasks,
        mode: _settings.completionRule,
        userRole: _settings.userRole,
      );

      if (!validation.isAllowed) {
        if (!forceOverride) {
          return validation; // Blocked!
        }

        // Force Override requested
        if (!CompletionRules.canUserOverride(_settings.userRole)) {
          return const CompletionRuleValidationResult(
            isAllowed: false,
            message: 'Unauthorized: Only Admin or Secretary roles may execute an override.',
            canOverride: false,
          );
        }

        if (overrideReason == null || overrideReason.trim().isEmpty) {
          return const CompletionRuleValidationResult(
            isAllowed: false,
            message: 'A formal reason is required for executive override.',
            canOverride: true,
          );
        }

        // Apply override completion
        final updatedTask = task.copyWith(
          status: 'Completed',
          isOverridden: true,
          overrideReason: overrideReason.trim(),
          overrideBy: _settings.currentUserName,
          overrideAt: DateTime.now(),
          updatedAt: DateTime.now(),
          version: task.version + 1,
          deviceId: _settings.deviceId,
        );

        _tasks[taskIndex] = updatedTask;
        _persistTask(updatedTask);

        _logActivity(
          taskId: task.id,
          taskTitle: getTaskDisplayHierarchyTitle(updatedTask),
          oldState: task.status,
          newState: 'Completed',
          note: 'Completed by override: $overrideReason',
          isOverride: true,
          overrideReason: overrideReason.trim(),
          meetingId: _activeMeeting?.id ?? task.meetingId,
        );

        notifyListeners();
        return const CompletionRuleValidationResult(isAllowed: true);
      }
    }

    // Normal state transition
    final updatedTask = task.copyWith(
      status: newStatus,
      isOverridden: false,
      updatedAt: DateTime.now(),
      version: task.version + 1,
      deviceId: _settings.deviceId,
    );

    _tasks[taskIndex] = updatedTask;
    _persistTask(updatedTask);

    _logActivity(
      taskId: task.id,
      taskTitle: getTaskDisplayHierarchyTitle(updatedTask),
      oldState: task.status,
      newState: newStatus,
      note: 'State updated to $newStatus',
      meetingId: _activeMeeting?.id ?? task.meetingId,
    );

    notifyListeners();
    return const CompletionRuleValidationResult(isAllowed: true);
  }

  String _formatDeadlineLabel(DateTime? d) {
    if (d == null) return 'None';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Full edit for Main Task or Subtask: Title, Description, Assigned Persons, Deadline, and Notes
  void editTask({
    required String taskId,
    required String title,
    String? description,
    required List<String> assignedMemberIds,
    DateTime? deadline,
    required String note,
  }) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx == -1) return;

    final oldTask = _tasks[idx];
    final oldDeadlineStr = _formatDeadlineLabel(oldTask.deadline);
    final newDeadlineStr = _formatDeadlineLabel(deadline);

    final updated = oldTask.copyWith(
      title: title.trim().isEmpty ? oldTask.title : title.trim(),
      description: description != null ? description.trim() : oldTask.description,
      assignedMemberIds: assignedMemberIds,
      deadline: deadline,
      clearDeadline: deadline == null,
      note: note.trim(),
      updatedAt: DateTime.now(),
      version: oldTask.version + 1,
      deviceId: _settings.deviceId,
    );

    _tasks[idx] = updated;
    _persistTask(updated);

    if (oldDeadlineStr != newDeadlineStr) {
      _logActivity(
        taskId: taskId,
        taskTitle: getTaskDisplayHierarchyTitle(updated),
        oldState: 'DEADLINE',
        newState: newDeadlineStr,
        note: 'Deadline changed from $oldDeadlineStr to $newDeadlineStr',
        meetingId: _activeMeeting?.id ?? updated.meetingId,
      );
    }

    notifyListeners();
  }

  void updateTaskNote(String taskId, String note) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx != -1) {
      _tasks[idx] = _tasks[idx].copyWith(
        note: note.trim(),
        updatedAt: DateTime.now(),
        version: _tasks[idx].version + 1,
        deviceId: _settings.deviceId,
      );
      _persistTask(_tasks[idx]);
      notifyListeners();
    }
  }

  void updateTaskDeadline(String taskId, DateTime? newDeadline) {
    final idx = _tasks.indexWhere((t) => t.id == taskId);
    if (idx != -1) {
      final task = _tasks[idx];
      final oldDeadlineStr = _formatDeadlineLabel(task.deadline);
      final newDeadlineStr = _formatDeadlineLabel(newDeadline);
      if (oldDeadlineStr == newDeadlineStr) return;

      _tasks[idx] = task.copyWith(
        deadline: newDeadline,
        clearDeadline: newDeadline == null,
        updatedAt: DateTime.now(),
        version: task.version + 1,
        deviceId: _settings.deviceId,
      );
      _persistTask(_tasks[idx]);

      _logActivity(
        taskId: taskId,
        taskTitle: getTaskDisplayHierarchyTitle(_tasks[idx]),
        oldState: 'DEADLINE',
        newState: newDeadlineStr,
        note: 'Deadline changed from $oldDeadlineStr to $newDeadlineStr',
        meetingId: _activeMeeting?.id ?? task.meetingId,
      );
      notifyListeners();
    }
  }

  /// True ONLY when an active meeting is running AND [task] was newly added in that active meeting.
  /// Past tasks from earlier sessions can NEVER be deleted.
  bool canDeleteTaskInActiveMeeting(TaskItem task) {
    if (_activeMeeting == null || task.isDeleted) return false;
    return task.meetingId == _activeMeeting!.id;
  }

  /// Soft-deletes a task (and its subtasks, if a main task) ONLY if it was added during the current active meeting.
  /// Rejects deletion of any past meeting tasks.
  String? deleteTaskInActiveMeeting(String taskId) {
    if (_activeMeeting == null) {
      return 'Tasks can only be deleted while an active meeting session is in progress.';
    }
    final idx = _tasks.indexWhere((t) => t.id == taskId && !t.isDeleted);
    if (idx == -1) {
      return 'Task not found.';
    }
    final target = _tasks[idx];
    if (target.meetingId != _activeMeeting!.id) {
      return 'Past tasks cannot be deleted. Only tasks newly added in the current meeting can be removed.';
    }

    final now = DateTime.now();
    final idsToDelete = <String>{
      target.id,
      if (target.isMainTask)
        ..._tasks
            .where((s) => !s.isDeleted && s.parentTaskId == target.id)
            .map((s) => s.id),
    };

    final deletedTaskRecords = <TaskItem>[];
    for (final t in _tasks) {
      if (idsToDelete.contains(t.id)) {
        deletedTaskRecords.add(
          t.copyWith(
            isDeleted: true,
            updatedAt: now,
            version: t.version + 1,
            deviceId: _settings.deviceId,
          ),
        );
      }
    }
    _tasks.removeWhere((t) => idsToDelete.contains(t.id));

    final deletedLogRecords = <ActivityLog>[];
    for (final l in _activityLogs) {
      if (idsToDelete.contains(l.taskId)) {
        deletedLogRecords.add(
          l.copyWith(
            isDeleted: true,
            updatedAt: now,
            version: l.version + 1,
            deviceId: _settings.deviceId,
          ),
        );
      }
    }
    _activityLogs.removeWhere((l) => idsToDelete.contains(l.taskId));

    if (LocalDatabase.instance.isReady) {
      for (final dt in deletedTaskRecords) {
        LocalDatabase.instance.insertTask(dt);
      }
      for (final dl in deletedLogRecords) {
        LocalDatabase.instance.insertActivityLog(dl);
      }
      SyncService.instance.scheduleImmediateSync();
    }

    notifyListeners();
    return null;
  }

  // --- Member Operations ---
  Member addMember({
    required String name,
    String? email,
    String? designation,
  }) {
    final now = DateTime.now();
    final member = Member(
      id: _uuid.v4(),
      name: name.trim(),
      email: email?.trim() ?? '',
      designation: designation?.trim() ?? 'Member',
      isActive: true,
      createdAt: now,
      updatedAt: now,
      deviceId: _settings.deviceId,
    );
    _members.add(member);
    _persistMember(member);
    notifyListeners();
    return member;
  }

  void updateMember(Member updated) {
    final idx = _members.indexWhere((m) => m.id == updated.id);
    if (idx != -1) {
      _members[idx] = updated.copyWith(
        updatedAt: DateTime.now(),
        version: _members[idx].version + 1,
        deviceId: _settings.deviceId,
      );
      _persistMember(_members[idx]);
      notifyListeners();
    }
  }

  void toggleMemberActive(String memberId) {
    if (!isAdmin) return;
    final idx = _members.indexWhere((m) => m.id == memberId);
    if (idx != -1) {
      final newActive = !_members[idx].isActive;
      final m = _members[idx].copyWith(
        isActive: newActive,
        updatedAt: DateTime.now(),
        version: _members[idx].version + 1,
        deviceId: _settings.deviceId,
      );
      _members[idx] = m;
      _persistMember(m);
      _syncMemberAccountStatus(m, newActive);
      notifyListeners();
    }
  }

  /// Admin Only: Remove member from active roster and preserve them in Past Members list
  /// so all historical meetings and tasks assigned to them keep their identity.
  void deleteMember(String memberId) {
    if (!isAdmin) return;
    final idx = _members.indexWhere((m) => m.id == memberId);
    if (idx != -1) {
      final archived = _members[idx].copyWith(
        isActive: false,
        isDeleted: false,
        updatedAt: DateTime.now(),
        version: _members[idx].version + 1,
        deviceId: _settings.deviceId,
      );
      _members[idx] = archived;
      _persistMember(archived);
      _syncMemberAccountStatus(archived, false);
      notifyListeners();
    }
  }

  void restoreMember(String memberId) {
    if (!isAdmin) return;
    final idx = _members.indexWhere((m) => m.id == memberId);
    if (idx != -1 && !_members[idx].isActive) {
      final restored = _members[idx].copyWith(
        isActive: true,
        updatedAt: DateTime.now(),
        version: _members[idx].version + 1,
        deviceId: _settings.deviceId,
      );
      _members[idx] = restored;
      _persistMember(restored);
      _syncMemberAccountStatus(restored, true);
      notifyListeners();
    }
  }

  void _syncMemberAccountStatus(Member member, bool isActive) {
    final cleanEmail = member.email.trim().toLowerCase();
    final accIdx = _accounts.indexWhere(
      (a) => a.memberId == member.id || (cleanEmail.isNotEmpty && a.email.toLowerCase() == cleanEmail),
    );
    String targetId = member.id;
    if (accIdx != -1) {
      targetId = _accounts[accIdx].id;
      _accounts[accIdx] = _accounts[accIdx].copyWith(isActive: isActive, updatedAt: DateTime.now());
      if (LocalDatabase.instance.isReady) {
        LocalDatabase.instance.saveAccounts(_accounts);
      }
    }
    _recordLocalAccountActivity(
      actionType: isActive ? 'MEMBER_RESTORED' : 'MEMBER_ARCHIVED',
      targetInfo: cleanEmail.isNotEmpty ? cleanEmail : member.name,
      details: isActive
          ? 'Admin restored ${member.name} to Active Members.'
          : 'Admin moved ${member.name} to Past Members.',
    );
    SyncService.instance.updateMemberAccountStatus(accountOrMemberId: targetId, isActive: isActive);
  }

  Member? getMember(String id) {
    try {
      return _members.firstWhere((m) => m.id == id);
    } catch (_) {
      return null;
    }
  }

  List<Member> getMembers(List<String> ids) {
    return _members.where((m) => ids.contains(m.id)).toList();
  }

  // --- Subtask & Query Helpers ---
  TaskItem? getParentMainTask(TaskItem task) {
    if (task.parentTaskId == null) return null;
    try {
      return _tasks.firstWhere((t) => t.id == task.parentTaskId && !t.isDeleted);
    } catch (_) {
      return null;
    }
  }

  String getTaskDisplayHierarchyTitle(TaskItem task) {
    if (task.isSubtask) {
      final parent = getParentMainTask(task);
      if (parent != null) {
        return '${parent.title} > ${task.title}';
      }
    }
    return task.title;
  }

  List<TaskItem> getSubtasks(String parentTaskId) {
    return _tasks.where((t) => t.parentTaskId == parentTaskId && !t.isDeleted).toList();
  }

  Meeting? getMeetingById(String meetingId) {
    for (final m in _meetings) {
      if (m.id == meetingId) return m;
    }
    return null;
  }

  /// Resolves whether [task] belongs to a Management ('MANAGEMENT' / M) or Principal ('PRINCIPAL' / P) meeting
  String getTaskMeetingType(TaskItem task) {
    final direct = getMeetingById(task.meetingId);
    if (direct != null) return direct.meetingType;
    if (task.parentTaskId != null) {
      final parent = getParentMainTask(task);
      if (parent != null) {
        final pm = getMeetingById(parent.meetingId);
        if (pm != null) return pm.meetingType;
      }
    }
    return Meeting.typeManagement;
  }

  /// Short track indicator: 'M' for Management Meeting, 'P' for Principal Meeting
  String getTaskTrackCode(TaskItem task) =>
      getTaskMeetingType(task).toUpperCase() == Meeting.typePrincipal ? 'P' : 'M';

  List<TaskItem> getMainTasks({String trackFilter = 'ALL'}) {
    return _tasks.where((t) {
      if (!t.isMainTask || t.isDeleted) return false;
      if (trackFilter == 'M') return getTaskTrackCode(t) == 'M';
      if (trackFilter == 'P') return getTaskTrackCode(t) == 'P';
      return true;
    }).toList();
  }

  /// Expands a list of main tasks so each main task is immediately followed by all its subtasks
  List<TaskItem> expandMainTasksWithSubtasks(List<TaskItem> mainTasks) {
    final List<TaskItem> expanded = [];
    for (final main in mainTasks) {
      expanded.add(main);
      expanded.addAll(getSubtasks(main.id));
    }
    return expanded;
  }

  /// Subtasks newly added in [targetMeeting] under a Main Task that originated in a PAST meeting
  List<TaskItem> getOrphanNewSubtasksForPastTasks({Meeting? targetMeeting}) {
    final refMeeting = targetMeeting ?? _activeMeeting;
    if (refMeeting == null) return [];

    return _tasks.where((t) {
      if (!t.isSubtask || t.isDeleted) return false;
      if (t.meetingId != refMeeting.id) return false;
      final parent = getParentMainTask(t);
      if (parent == null) return false;
      return parent.meetingId != refMeeting.id;
    }).toList();
  }

  /// Carry-Forward tasks for active meeting (or a specific meeting):
  /// All Pending and In Progress tasks from prior meetings (marked "carried from <date>")
  /// Plus any prior tasks modified or given new subtasks during this session.
  List<TaskItem> getCarriedForwardTasks({Meeting? targetMeeting}) {
    final refMeeting = targetMeeting ?? _activeMeeting;
    if (refMeeting == null) return [];

    final refMeetingEndOfDay = DateTime(
      refMeeting.meetingDate.year,
      refMeeting.meetingDate.month,
      refMeeting.meetingDate.day,
      23,
      59,
      59,
      999,
    );

    final targetType = refMeeting.meetingType.toUpperCase();

    return _tasks.where((t) {
      if (!t.isMainTask || t.isDeleted) return false;
      // Must not be a task originated in this meeting
      if (t.meetingId == refMeeting.id) return false;
      // Strictly segregate past tasks by meeting type:
      // Principal meetings carry forward ONLY Principal past tasks;
      // Management meetings carry forward ONLY Management past tasks.
      if (getTaskMeetingType(t).toUpperCase() != targetType) return false;

      final subs = getSubtasks(t.id);
      final hasNewSubtaskInThisMeeting = subs.any((s) => s.meetingId == refMeeting.id);
      final wasModifiedInThisMeeting = hasNewSubtaskInThisMeeting ||
          _activityLogs.any(
            (l) => !l.isDeleted && l.meetingId == refMeeting.id && (l.taskId == t.id || subs.any((s) => s.id == l.taskId)),
          );

      // Do not carry forward tasks that were created in a FUTURE meeting after refMeeting
      if (!wasModifiedInThisMeeting) {
        if (t.originMeetingDate.isAfter(refMeetingEndOfDay) && t.createdAt.isAfter(refMeeting.createdAt)) {
          return false;
        }
        if (t.createdAt.isAfter(refMeeting.createdAt) && targetMeeting != null && _activeMeeting?.id != refMeeting.id) {
          final originMeet = _meetings.where((m) => m.id == t.meetingId).firstOrNull;
          if (originMeet != null && originMeet.createdAt.isAfter(refMeeting.createdAt)) {
            return false;
          }
        }
      }

      final hasOpenSubtask = subs.any((s) => s.status == 'Pending' || s.status == 'In Progress');

      // Must be Pending or In Progress (or have an open subtask), or have work done in this session
      if (t.status != 'Pending' && t.status != 'In Progress' && !hasOpenSubtask && !wasModifiedInThisMeeting) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Tasks introduced new in the current or target meeting
  List<TaskItem> getNewTasksForMeeting({Meeting? targetMeeting}) {
    final refMeeting = targetMeeting ?? _activeMeeting;
    if (refMeeting == null) return [];

    return _tasks.where((t) {
      if (!t.isMainTask || t.isDeleted) return false;
      return t.meetingId == refMeeting.id;
    }).toList();
  }

  /// All main tasks visible in meeting view:
  /// Includes New Tasks + Carried-Forward Tasks
  List<TaskItem> getAllMeetingTasks({Meeting? targetMeeting}) {
    final newTasks = getNewTasksForMeeting(targetMeeting: targetMeeting);
    final carriedTasks = getCarriedForwardTasks(targetMeeting: targetMeeting);

    // Combine without duplicates
    final Set<String> seenIds = {};
    final List<TaskItem> combined = [];
    for (final task in [...newTasks, ...carriedTasks]) {
      if (seenIds.add(task.id)) {
        combined.add(task);
      }
    }
    return combined;
  }

  static bool isDeadlineChangeLog(ActivityLog l) {
    return l.oldState == 'DEADLINE' ||
        l.note.startsWith('Deadline adjusted to:') ||
        l.note.startsWith('Deadline changed');
  }

  /// Strictly actual State Transfers in a meeting (excludes NEW creation, note edits, and deadline changes)
  List<ActivityLog> getStateTransfersForMeeting(String meetingId) {
    return _activityLogs
        .where(
          (l) =>
              !l.isDeleted &&
              l.meetingId == meetingId &&
              l.oldState != 'NEW' &&
              !isDeadlineChangeLog(l) &&
              l.oldState != l.newState,
        )
        .toList();
  }

  /// Alias preserved for backward compatibility: returns strictly State Transfers
  List<ActivityLog> getWorkDoneForMeeting(String meetingId) {
    return getStateTransfersForMeeting(meetingId);
  }

  /// Separate Deadline Changes logged during a meeting
  List<ActivityLog> getDeadlineChangesForMeeting(String meetingId) {
    return _activityLogs
        .where((l) => !l.isDeleted && l.meetingId == meetingId && isDeadlineChangeLog(l))
        .toList();
  }

  // Filtered Lists for Separate Views
  List<TaskItem> get pendingTasks => _tasks.where((t) => t.isMainTask && !t.isDeleted && t.status == 'Pending').toList();
  List<TaskItem> get inProgressTasks => _tasks.where((t) => t.isMainTask && !t.isDeleted && t.status == 'In Progress').toList();
  List<TaskItem> get completedTasks => _tasks.where((t) => t.isMainTask && !t.isDeleted && t.status == 'Completed').toList();
  List<TaskItem> get eliminatedTasks => _tasks.where((t) => t.isMainTask && !t.isDeleted && t.status == 'Eliminated').toList();

  void _logActivity({
    required String taskId,
    required String taskTitle,
    required String oldState,
    required String newState,
    required String note,
    bool isOverride = false,
    String? overrideReason,
    String? meetingId,
  }) {
    final entry = ActivityLog(
      id: _uuid.v4(),
      taskId: taskId,
      meetingId: meetingId,
      taskTitle: taskTitle,
      oldState: oldState,
      newState: newState,
      userId: _settings.currentUserId,
      userName: _settings.currentUserName,
      timestamp: DateTime.now(),
      note: note,
      isOverride: isOverride,
      overrideReason: overrideReason,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      deviceId: _settings.deviceId,
    );
    _activityLogs.insert(0, entry);
    if (LocalDatabase.instance.isReady) {
      LocalDatabase.instance.insertActivityLog(entry);
      SyncService.instance.scheduleImmediateSync();
    }
  }

  // Seed Initial Institutional Directory (fresh start: no sample meetings or tasks)
  void _initSeedData() {
    final pastDate1 = DateTime.now().subtract(const Duration(days: 45));

    // Starter Institutional Members (overwritten by local/cloud registry once present)
    final m1 = Member(id: 'm-1', name: 'Dr. Evelyn Vance', email: 'vance@institution.gov', designation: 'Secretary-General', createdAt: pastDate1, updatedAt: pastDate1);
    final m2 = Member(id: 'm-2', name: 'Prof. Marcus Chen', email: 'chen@institution.gov', designation: 'Director of Technology', createdAt: pastDate1, updatedAt: pastDate1);
    final m3 = Member(id: 'm-3', name: 'Hon. Alistair Finch', email: 'finch@institution.gov', designation: 'Head of Audit & Compliance', createdAt: pastDate1, updatedAt: pastDate1);
    final m4 = Member(id: 'm-4', name: 'Sarah Jenkins, Esq.', email: 'jenkins@institution.gov', designation: 'Legal Counsel', createdAt: pastDate1, updatedAt: pastDate1);
    final m5 = Member(id: 'm-5', name: 'David Okafor', email: 'okafor@institution.gov', designation: 'Chief Operations Officer', createdAt: pastDate1, updatedAt: pastDate1);
    _members.addAll([m1, m2, m3, m4, m5]);
    _meetings.clear();
    _tasks.clear();
    _activityLogs.clear();
    _activeMeeting = null;
  }
}
