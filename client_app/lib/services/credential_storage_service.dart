import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class SavedAccount {
  final String email;
  final String fullName;
  final String avatarUrl;
  final String? password;
  final String? accessToken;
  final String authProvider; // 'google' | 'local'
  final bool biometricEnabled;
  final String lastLoginAt;

  const SavedAccount({
    required this.email,
    required this.fullName,
    this.avatarUrl = '',
    this.password,
    this.accessToken,
    this.authProvider = 'local',
    this.biometricEnabled = true,
    required this.lastLoginAt,
  });

  bool get hasPassword => password != null && password!.isNotEmpty;
  bool get isGoogle => authProvider == 'google';

  SavedAccount copyWith({
    String? email,
    String? fullName,
    String? avatarUrl,
    String? password,
    String? accessToken,
    String? authProvider,
    bool? biometricEnabled,
    String? lastLoginAt,
  }) {
    return SavedAccount(
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      password: password ?? this.password,
      accessToken: accessToken ?? this.accessToken,
      authProvider: authProvider ?? this.authProvider,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'email': email,
        'fullName': fullName,
        'avatarUrl': avatarUrl,
        'p': password != null && password!.isNotEmpty
            ? base64Encode(utf8.encode(password!))
            : null,
        't': accessToken != null && accessToken!.isNotEmpty
            ? base64Encode(utf8.encode(accessToken!))
            : null,
        'authProvider': authProvider,
        'biometricEnabled': biometricEnabled,
        'lastLoginAt': lastLoginAt,
      };

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    String? decodeField(dynamic raw) {
      if (raw == null || raw.toString().isEmpty) return null;
      try {
        return utf8.decode(base64Decode(raw.toString()));
      } catch (_) {
        return raw.toString();
      }
    }

    return SavedAccount(
      email: json['email']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      password: decodeField(json['p']),
      accessToken: decodeField(json['t']),
      authProvider: json['authProvider']?.toString() ?? 'local',
      biometricEnabled: json['biometricEnabled'] as bool? ?? true,
      lastLoginAt: json['lastLoginAt']?.toString() ?? DateTime.now().toIso8601String(),
    );
  }
}

/// Quản lý danh sách tài khoản đã ghi nhớ (Email/Gmail, mật khẩu, phiên & Face ID)
class CredentialStorageService {
  static const String _keySavedAccounts = 'saved_accounts_v1';

  static Future<List<SavedAccount>> getSavedAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySavedAccounts);
    if (raw == null || raw.isEmpty) return [];

    try {
      final list = jsonDecode(raw) as List<dynamic>;
      final accounts = list
          .map((e) => SavedAccount.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((a) => a.email.isNotEmpty)
          .toList();
      accounts.sort((a, b) => b.lastLoginAt.compareTo(a.lastLoginAt));
      return accounts;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _persistAccounts(List<SavedAccount> accounts) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(accounts.map((a) => a.toJson()).toList());
    await prefs.setString(_keySavedAccounts, encoded);
  }

  static Future<SavedAccount?> getLastAccount() async {
    final accounts = await getSavedAccounts();
    return accounts.isNotEmpty ? accounts.first : null;
  }

  static Future<SavedAccount?> getLastGoogleAccount() async {
    final accounts = await getSavedAccounts();
    try {
      return accounts.firstWhere((a) => a.isGoogle);
    } catch (_) {
      return null;
    }
  }

  static Future<SavedAccount?> getAccountByEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    final accounts = await getSavedAccounts();
    try {
      return accounts.firstWhere((a) => a.email.toLowerCase() == normalized);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveOrUpdateAccount({
    required String email,
    required String fullName,
    String avatarUrl = '',
    String? password,
    String? accessToken,
    String? authProvider,
    bool? biometricEnabled,
  }) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) return;

    final accounts = await getSavedAccounts();
    final idx = accounts.indexWhere(
      (a) => a.email.toLowerCase() == trimmedEmail.toLowerCase(),
    );

    final now = DateTime.now().toIso8601String();
    if (idx != -1) {
      final existing = accounts[idx];
      accounts[idx] = existing.copyWith(
        fullName: fullName.isNotEmpty ? fullName : existing.fullName,
        avatarUrl: avatarUrl.isNotEmpty ? avatarUrl : existing.avatarUrl,
        password: (password != null && password.isNotEmpty) ? password : existing.password,
        accessToken:
            (accessToken != null && accessToken.isNotEmpty) ? accessToken : existing.accessToken,
        authProvider: authProvider ?? existing.authProvider,
        biometricEnabled: biometricEnabled ?? existing.biometricEnabled,
        lastLoginAt: now,
      );
    } else {
      accounts.insert(
        0,
        SavedAccount(
          email: trimmedEmail,
          fullName: fullName.isNotEmpty ? fullName : trimmedEmail.split('@').first,
          avatarUrl: avatarUrl,
          password: password,
          accessToken: accessToken,
          authProvider: authProvider ?? 'local',
          biometricEnabled: biometricEnabled ?? true,
          lastLoginAt: now,
        ),
      );
    }

    accounts.sort((a, b) => b.lastLoginAt.compareTo(a.lastLoginAt));
    await _persistAccounts(accounts);
  }

  static Future<void> updatePasswordForEmail(
    String email,
    String password, {
    bool? biometricEnabled,
  }) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty || password.isEmpty) return;

    final accounts = await getSavedAccounts();
    final idx = accounts.indexWhere(
      (a) => a.email.toLowerCase() == trimmedEmail.toLowerCase(),
    );

    if (idx != -1) {
      accounts[idx] = accounts[idx].copyWith(
        password: password,
        biometricEnabled: biometricEnabled ?? accounts[idx].biometricEnabled,
        lastLoginAt: DateTime.now().toIso8601String(),
      );
      await _persistAccounts(accounts);
    } else {
      await saveOrUpdateAccount(
        email: trimmedEmail,
        fullName: trimmedEmail.split('@').first,
        password: password,
        biometricEnabled: biometricEnabled ?? true,
      );
    }
  }

  static Future<void> setBiometricEnabled(String email, bool enabled) async {
    final trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) return;
    final accounts = await getSavedAccounts();
    final idx = accounts.indexWhere(
      (a) => a.email.toLowerCase() == trimmedEmail.toLowerCase(),
    );
    if (idx != -1) {
      accounts[idx] = accounts[idx].copyWith(biometricEnabled: enabled);
      await _persistAccounts(accounts);
    }
  }

  static Future<void> removeAccount(String email) async {
    final accounts = await getSavedAccounts();
    accounts.removeWhere((a) => a.email.toLowerCase() == email.trim().toLowerCase());
    await _persistAccounts(accounts);
  }

  static Future<void> clearAllAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keySavedAccounts);
  }
}
