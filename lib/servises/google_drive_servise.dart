import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis_auth/auth_io.dart' as auth;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher_string.dart';

// Custom AuthClient for google_sign_in on mobile
class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _client.send(request..headers.addAll(_headers));
  }
}

class GoogleDriveService {
  static final GoogleDriveService instance = GoogleDriveService._init();
  GoogleDriveService._init();

  // For mobile
  GoogleSignIn? _googleSignIn;
  GoogleSignInAccount? _currentUser;

  // For desktop/web
  static const _desktopClientId = '1064040465252-tgvivjh21l1kp8b76l7ahoqkhcb9vst5.apps.googleusercontent.com';
  static const _desktopClientSecret = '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';
  http.Client? _client;

  drive.DriveApi? _driveApi;

  // Track sync status
  final bool _isSyncing = false;
  Completer<void>? _syncCompleter;

  bool get isSyncing => _isSyncing;

  bool isSignedIn() {
    if (Platform.isAndroid || Platform.isIOS) {
      return _currentUser != null;
    } else {
      return _client != null;
    }
  }

  GoogleSignInAccount? getCurrentUser() => _currentUser;

  Future<void> _initGoogleSignIn() async {
    _googleSignIn ??= GoogleSignIn(scopes: [drive.DriveApi.driveFileScope]);
  }

  Future<void> signInSilently() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await _initGoogleSignIn();
        _currentUser = await _googleSignIn!.signInSilently();
        if (_currentUser != null) {
          final authHeaders = await _currentUser!.authHeaders;
          _client = GoogleAuthClient(authHeaders);
          _driveApi = drive.DriveApi(_client!);
        }
      } else if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        // Try to load saved credentials for desktop
        final authClient = await _loadSavedCredentials();
        if (authClient != null) {
          _client = authClient;
          _driveApi = drive.DriveApi(_client!);
        }
      }
    } catch (e) {
      // print('Silent sign-in failed: $e');
      // This is normal - user may not have signed in before
    }
  }

  Future<bool> signInInteractively() async {
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await _initGoogleSignIn();
        _currentUser = await _googleSignIn!.signIn();
        if (_currentUser == null) return false; // User cancelled

        final authHeaders = await _currentUser!.authHeaders;
        _client = GoogleAuthClient(authHeaders);
      } else if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        // Use the browser-based flow for desktop and web
        final clientId = auth.ClientId(_desktopClientId, _desktopClientSecret);
        final scopes = [drive.DriveApi.driveFileScope];

        _client = await auth.clientViaUserConsent(
          clientId,
          scopes,
          _prompt,
        );

        // Save credentials for future silent sign-in
        await _saveCredentials((_client as auth.AuthClient).credentials);
      }

      _driveApi = drive.DriveApi(_client!);
      return true;
    } catch (e) {
      // print('Interactive sign-in error: $e');
      // Clear any partial state
      _client?.close();
      _client = null;
      _currentUser = null;
      _driveApi = null;
      return false;
    }
  }

  void _prompt(String url) async {
    if (await canLaunchUrlString(url)) {
      await launchUrlString(url);
    } else {
      // print('Could not launch $url');
    }
  }

  Future<void> _saveCredentials(auth.AccessCredentials credentials) async {
    // Save credentials to SharedPreferences for desktop
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final prefs = await SharedPreferences.getInstance();
      final accessToken = credentials.accessToken.data;
      final refreshToken = credentials.refreshToken;
      final expiry = credentials.accessToken.expiry;

      await prefs.setString('google_access_token', accessToken);
      if (refreshToken != null) {
        await prefs.setString('google_refresh_token', refreshToken);
      }
      await prefs.setInt('google_token_expiry', expiry.millisecondsSinceEpoch);
    }
  }

  Future<auth.AuthClient?> _loadSavedCredentials() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final prefs = await SharedPreferences.getInstance();
      final accessToken = prefs.getString('google_access_token');
      final refreshToken = prefs.getString('google_refresh_token');
      final expiry = prefs.getInt('google_token_expiry');

      if (accessToken != null && refreshToken != null && expiry != null) {
        final clientId = auth.ClientId(_desktopClientId, _desktopClientSecret);
        final credentials = auth.AccessCredentials(
          auth.AccessToken('Bearer', accessToken, DateTime.fromMillisecondsSinceEpoch(expiry)),
          refreshToken,
          [drive.DriveApi.driveFileScope],
        );

        final client = auth.autoRefreshingClient(
            clientId, credentials, http.Client());

        return client;
      }
    }
    return null;
  }

  Future<void> signOut() async {
    if (_currentUser != null) {
      await _googleSignIn?.signOut();
    }

    // Clear saved credentials
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('google_access_token');
      await prefs.remove('google_refresh_token');
      await prefs.remove('google_token_expiry');
    }

    _client?.close();
    _client = null;
    _currentUser = null;
    _driveApi = null;
  }

  Future<void> waitForSync() async {
    if (_syncCompleter != null) {
      await _syncCompleter!.future;
    }
  }

  Future<drive.File> _createAppFolderIfNotExists() async {
    if (_driveApi == null) throw Exception('Not signed in');

    const appFolderName = 'StoreManagerApp';
    try {
      final folders = await _driveApi!.files.list(
        q: "mimeType='application/vnd.google-apps.folder' and name='$appFolderName' and trashed=false",
        $fields: "files(id, name)",
      );

      if (folders.files != null && folders.files!.isNotEmpty) {
        return folders.files!.first;
      }

      final folder = await _driveApi!.files.create(
        drive.File()..name = appFolderName..mimeType = 'application/vnd.google-apps.folder',
        $fields: "id, name",
      );
      return folder;
    } catch (e) {
      // print('Error creating app folder: $e');
      rethrow;
    }
  }

  Future<List<dynamic>> getProducts() async {
    try {
      final dynamic content = await _getFileContent('products.json');
      if (content is List) {
        return List<dynamic>.from(content);
      }
      return <dynamic>[];
    } catch (e) {
      // print('Error getting products from Google Drive: $e');
      return <dynamic>[];
    }
  }

  Future<void> saveProducts(List<dynamic> products) async {
    await _saveFileContent('products.json', jsonEncode(products));
  }

  Future<List<dynamic>> getCategories() async {
    try {
      final dynamic content = await _getFileContent('categories.json');
      if (content is List) {
        return List<dynamic>.from(content);
      }
      return <dynamic>[];
    } catch (e) {
      // print('Error getting categories from Google Drive: $e');
      return <dynamic>[];
    }
  }

  Future<void> saveCategories(List<dynamic> categories) async {
    await _saveFileContent('categories.json', jsonEncode(categories));
  }

  Future<List<dynamic>> getTransactions() async {
    try {
      final dynamic content = await _getFileContent('transactions.json');
      if (content is List) {
        return List<dynamic>.from(content);
      }
      return <dynamic>[];
    } catch (e) {
      // print('Error getting transactions from Google Drive: $e');
      return <dynamic>[];
    }
  }

  Future<void> saveTransactions(List<dynamic> transactions) async {
    await _saveFileContent('transactions.json', jsonEncode(transactions));
  }

  Future<dynamic> _getFileContent(String fileName) async {
    if (_driveApi == null) throw Exception('Not signed in. Cannot fetch from cloud.');

    try {
      final appFolder = await _createAppFolderIfNotExists();
      final files = await _driveApi!.files.list(
        q: "'${appFolder.id}' in parents and name='$fileName' and trashed=false",
        $fields: "files(id)",
      );

      if (files.files == null || files.files!.isEmpty) {
        return [];
      }

      final fileId = files.files!.first.id!;
      final media = await _driveApi!.files.get(fileId, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;

      final content = await utf8.decodeStream(media.stream);
      if (content.trim().isEmpty) {
        return [];
      }
      return jsonDecode(content);
    } catch (e) {
      // print('Error reading file $fileName: $e');
      rethrow;
    }
  }

  Future<void> _saveFileContent(String fileName, String content) async {
    if (_driveApi == null) throw Exception('Not signed in. Cannot save to cloud.');

    try {
      final appFolder = await _createAppFolderIfNotExists();
      final files = await _driveApi!.files.list(
        q: "'${appFolder.id}' in parents and name='$fileName' and trashed=false",
        $fields: "files(id)",
      );

      final media = drive.Media(Stream.value(utf8.encode(content)), content.length);

      if (files.files != null && files.files!.isNotEmpty) {
        final fileId = files.files!.first.id!;
        await _driveApi!.files.update(drive.File(), fileId, uploadMedia: media);
      } else {
        final file = drive.File()..name = fileName..parents = [appFolder.id!];
        await _driveApi!.files.create(file, uploadMedia: media);
      }
    } catch (e) {
      // print('Error saving file $fileName: $e');
      rethrow;
    }
  }
}
