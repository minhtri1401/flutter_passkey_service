// ignore_for_file: use_key_in_widget_constructors

import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_passkey_service/flutter_passkey_service.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';

class PasskeyExample extends StatefulWidget {
  @override
  // ignore: library_private_types_in_public_api
  _PasskeyExampleState createState() => _PasskeyExampleState();
}

class _PasskeyExampleState extends State<PasskeyExample> {
  String _status = 'Ready';
  bool _isLoading = false;
  bool _useSecurityKey = false;
  ClientCapabilities? _capabilities;
  String? _capabilitiesError;
  bool _capabilitiesLoading = false;
  // Last registered credential id (base64url), used by the Signal API buttons.
  String? _lastCredentialId;
  static const _exampleUserId = 'dXNlci0xMjM';
  // Fake login form for the savePassword example.
  final _usernameController = TextEditingController(text: 'user@example.com');
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadCapabilities();
  }

  Future<void> _loadCapabilities() async {
    setState(() {
      _capabilitiesLoading = true;
      _capabilitiesError = null;
    });
    try {
      final caps = await FlutterPasskeyService.getClientCapabilities();
      if (!mounted) return;
      setState(() {
        _capabilities = caps;
        _capabilitiesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _capabilitiesError = e.toString();
        _capabilitiesLoading = false;
      });
    }
  }

  // Set with --dart-define=PASSKEY_RP_ID=your.domain
  static const _nativeRpId = String.fromEnvironment(
    'PASSKEY_RP_ID',
    defaultValue: 'example.com',
  );

  /// On web the rpId must match the page host (use `localhost` locally);
  /// on mobile it is the domain your association files are hosted on.
  String get _rpId => kIsWeb ? Uri.base.host : _nativeRpId;

  RegisterGenerateOptionData _buildRegistrationOptions() {
    return FlutterPasskeyService.createRegistrationOptions(
      // Get this from your server
      challenge: 'your-server-generated-challenge',
      rpName: 'My App',
      rpId: _rpId, // Your domain
      userId: 'dXNlci0xMjM', // base64url of the user handle bytes ("user-123")
      username: 'user@example.com',
      displayName: 'John Doe',
      authenticatorAttachment: _useSecurityKey ? 'cross-platform' : 'platform',
      hints: _useSecurityKey ? const ['security-key'] : null,
    );
  }

  /// Example: Register conditionally (no UI unless the platform allows it)
  Future<void> _registerConditionally() async {
    setState(() {
      _isLoading = true;
      _status = 'Registering conditionally...';
    });
    try {
      final result = await FlutterPasskeyService.registerConditionally(
        _buildRegistrationOptions(),
      );
      setState(() {
        _lastCredentialId = result.id;
        _status = 'Conditional registration succeeded!\nID: ${result.id}';
        _isLoading = false;
      });
    } on PasskeyException catch (e) {
      if (e.errorType == PasskeyErrorType.conditionalCreateNotPerformed) {
        setState(() {
          _status = 'Conditional create: not performed (ignored)';
          _isLoading = false;
        });
      } else {
        _handleError(e);
      }
    } catch (e) {
      _handleError(e);
    }
  }

  /// Example: Register a new passkey
  Future<void> _registerPasskey() async {
    setState(() {
      _isLoading = true;
      _status = 'Registering passkey...';
    });

    try {
      // Method 1: Traditional approach
      final options = _buildRegistrationOptions();

      // Method 2: From JSON (simulating server response)
      // Uncomment to test JSON parsing:
      // final serverJson = getExampleRegistrationJson();
      // final options = FlutterPasskeyService.createRegistrationOptionsFromJson(serverJson);

      // Debug: Convert options to JSON for logging
      debugPrint('Registration options: ${options.toJsonString()}');

      // Register the passkey
      final result = await FlutterPasskeyService.register(options);

      setState(() {
        _lastCredentialId = result.id;
        _status = 'Passkey registered successfully!\nID: ${result.id}';
        _isLoading = false;
      });
    } catch (e) {
      _handleError(e);
    }
  }

  /// Example: Authenticate with existing passkey
  Future<void> _authenticateWithPasskey() async {
    setState(() {
      _isLoading = true;
      _status = 'Authenticating with passkey...';
    });

    try {
      // Method 1: Traditional approach
      final request = FlutterPasskeyService.createAuthenticationOptions(
        challenge:
            'your-server-generated-challenge', // Get this from your server
        rpId: _rpId, // Your domain
        // allowedCredentialIds: ['cred-id-1'], // Optional: restrict to specific credentials
        hints: _useSecurityKey ? const ['security-key'] : null,
      );

      // Method 2: From JSON (simulating server response)
      // Uncomment to test JSON parsing:
      // final serverJson = getExampleAuthenticationJson();
      // final request = FlutterPasskeyService.createAuthenticationOptionsFromJson(serverJson);

      // Debug: Convert request to JSON for logging
      debugPrint('Authentication request: ${request.toJsonString()}');

      // Authenticate with passkey
      final result = await FlutterPasskeyService.authenticate(request);

      setState(() {
        _status =
            'Authentication successful!\nSignature: ${result.response.signature.substring(0, 20)}...';
        _isLoading = false;
      });
    } catch (e) {
      _handleError(e);
    }
  }

  /// Example: Authenticate and Derive Key Encryption Key (KEK) using PRF
  Future<void> _deriveKEKWithPasskey() async {
    setState(() {
      _isLoading = true;
      _status = 'Deriving KEK with passkey PRF...';
    });

    try {
      // PRF expects exactly 32-byte salts, base64url encoded representations of an ArrayBuffer.
      // We generate a deterministic 32 random byte array for the example
      final randomBytes = List<int>.generate(32, (i) => i % 256);
      final prfSaltObject = base64Url.encode(randomBytes);

      final request = FlutterPasskeyService.createAuthenticationOptionsFromJson(
        {
          "challenge": "your-server-generated-challenge",
          "rpId": _rpId,
          "extensions": {
            "prf": {
              "eval": {"first": prfSaltObject},
            },
          },
        },
      );

      // Authenticate with passkey and execute PRF
      final result = await FlutterPasskeyService.authenticate(request);

      final prfResult = result.clientExtensionResults?.prf;
      String kekMessage = '';
      if (prfResult != null &&
          prfResult.results != null &&
          prfResult.results!['first'] != null) {
        kekMessage =
            '\nKEK Derived: ${prfResult.results!['first']?.substring(0, 15)}...';
      } else {
        kekMessage =
            '\nKEK Not Supported on this passkey. Ensure the passkey was registered with PRF support.';
      }

      setState(() {
        _status = 'Authentication successful!$kekMessage';
        _isLoading = false;
      });
    } catch (e) {
      _handleError(e);
    }
  }

  /// Example: Signal API. Hints to the credential manager; success only
  /// means the request was well-formed.
  Future<void> _runSignal(String label, Future<void> Function() call) async {
    setState(() {
      _isLoading = true;
      _status = '$label...';
    });
    try {
      await call();
      setState(() {
        _status = '$label: sent (request was well-formed)';
        _isLoading = false;
      });
    } catch (e) {
      _handleError(e);
    }
  }

  // 'AQID' is a fake base64url placeholder used until a passkey is registered.
  Future<void> _signalUnknownCredential() => _runSignal(
    'Signal unknown credential',
    () => FlutterPasskeyService.signalUnknownCredential(
      rpId: _rpId,
      credentialId: _lastCredentialId ?? 'AQID',
    ),
  );

  Future<void> _signalAllAcceptedCredentials() => _runSignal(
    'Signal all accepted credentials',
    () => FlutterPasskeyService.signalAllAcceptedCredentials(
      rpId: _rpId,
      userId: _exampleUserId,
      // Empty before any registration: an empty list means "this user has no
      // passkeys left".
      allAcceptedCredentialIds: [?_lastCredentialId],
    ),
  );

  Future<void> _signalCurrentUserDetails() => _runSignal(
    'Signal current user details',
    () => FlutterPasskeyService.signalCurrentUserDetails(
      rpId: _rpId,
      userId: _exampleUserId,
      name: 'user@example.com',
      displayName: 'John Doe',
    ),
  );

  /// Example: one sheet with saved passwords and passkeys. Shows the result
  /// type and, for passwords, the username only (never the password).
  Future<void> _signIn() async {
    setState(() {
      _isLoading = true;
      _status = 'Signing in...';
    });
    try {
      final request = FlutterPasskeyService.createAuthenticationOptions(
        challenge:
            'your-server-generated-challenge', // Get this from your server
        rpId: _rpId,
      );
      final result = await FlutterPasskeyService.signIn(passkey: request);
      setState(() {
        _status = switch (result) {
          PasskeySignInResult(:final credential) =>
            'Signed in with a passkey.\nID: ${credential.id}',
          PasswordSignInResult(:final username) =>
            'Signed in with a password.\nUsername: $username',
        };
        _isLoading = false;
      });
    } catch (e) {
      _handleError(e);
    }
  }

  /// Example: offer to save the fake form's password after a login.
  Future<void> _savePassword() async {
    setState(() {
      _isLoading = true;
      _status = 'Saving password...';
    });
    try {
      await FlutterPasskeyService.savePassword(
        username: _usernameController.text,
        password: _passwordController.text,
        domain: _rpId,
        title: 'Example',
      );
      setState(() {
        _status = 'Save password: request completed';
        _isLoading = false;
      });
    } catch (e) {
      _handleError(e);
    }
  }

  void _handleError(dynamic error) {
    setState(() {
      _isLoading = false;
    });

    String errorMessage = 'Unknown error occurred';

    if (error is PasskeyException) {
      // Handle structured passkey errors
      switch (error.errorType) {
        case PasskeyErrorType.userCancelled:
          errorMessage = 'User cancelled the operation';
          break;
        case PasskeyErrorType.noCredentialsAvailable:
          errorMessage = 'No passkeys available for authentication';
          break;
        case PasskeyErrorType.insufficientPermissions:
          errorMessage = 'Insufficient permissions for passkey operation';
          break;
        case PasskeyErrorType.invalidParameters:
          errorMessage = 'Invalid parameters: ${error.message}';
          break;
        default:
          errorMessage = "${error.message} (${error.details})";
      }
    } else {
      errorMessage = error.toString();
    }

    setState(() {
      _status = 'Error: $errorMessage';
    });

    // Show error dialog
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Passkey Error'),
        content: Text(errorMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Passkey Example')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(16.0),
          children: [
            Card(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Icon(
                      Icons.fingerprint,
                      size: 48,
                      color: Theme.of(context).primaryColor,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Passkey Demo',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    SizedBox(height: 8),
                    Text(
                      _status,
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _registerPasskey,
              icon: _isLoading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.person_add),
              label: Text('Register New Passkey'),
            ),
            SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _authenticateWithPasskey,
              icon: _isLoading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.login),
              label: Text('Authenticate with Passkey'),
            ),
            SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _deriveKEKWithPasskey,
              icon: _isLoading
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(Icons.shield),
              label: Text('Derive KEK (PRF Extension)'),
            ),
            SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _registerConditionally,
              icon: Icon(Icons.auto_awesome),
              label: Text('Register conditionally'),
            ),
            SwitchListTile(
              title: Text('Use security key'),
              subtitle: Text(
                "hints: ['security-key'], attachment: cross-platform",
              ),
              value: _useSecurityKey,
              onChanged: (v) => setState(() => _useSecurityKey = v),
            ),
            SizedBox(height: 8),
            Text('Signal API', style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 8),
            OutlinedButton(
              onPressed: _isLoading ? null : _signalUnknownCredential,
              child: Text('Signal unknown credential'),
            ),
            OutlinedButton(
              onPressed: _isLoading ? null : _signalAllAcceptedCredentials,
              child: Text('Signal all accepted credentials'),
            ),
            OutlinedButton(
              onPressed: _isLoading ? null : _signalCurrentUserDetails,
              child: Text('Signal current user details'),
            ),
            SizedBox(height: 8),
            Text('Passwords', style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: 8),
            OutlinedButton(
              onPressed: _isLoading ? null : _signIn,
              child: Text('Sign in (password or passkey)'),
            ),
            TextField(
              key: Key('password-form-username'),
              controller: _usernameController,
              decoration: InputDecoration(labelText: 'Username'),
            ),
            TextField(
              key: Key('password-form-password'),
              controller: _passwordController,
              obscureText: true,
              decoration: InputDecoration(labelText: 'Password'),
            ),
            OutlinedButton(
              onPressed: _isLoading ? null : _savePassword,
              child: Text('Save password'),
            ),
            SizedBox(height: 8),
            _buildCapabilitiesCard(),
            SizedBox(height: 16),
            Card(
              color: Colors.blue.shade50,
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Note:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text(
                      '• Replace challenge with real server-generated values\n'
                      '• Update rpId to match your domain\n'
                      '• Send results to your server for verification\n'
                      '• Handle different error types appropriately',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapabilitiesCard() {
    final caps = _capabilities;
    final entries = <String, bool?>{
      if (caps != null) ...{
        'passkeyPlatformAuthenticator': caps.passkeyPlatformAuthenticator,
        'securityKey': caps.securityKey,
        'hybridTransport': caps.hybridTransport,
        'conditionalCreate': caps.conditionalCreate,
        'conditionalGet': caps.conditionalGet,
        'prf': caps.prf,
        'largeBlob': caps.largeBlob,
        'signalUnknownCredential': caps.signalUnknownCredential,
        'signalAllAcceptedCredentials': caps.signalAllAcceptedCredentials,
        'signalCurrentUserDetails': caps.signalCurrentUserDetails,
        'passwordSignIn': caps.passwordSignIn,
        'passwordSave': caps.passwordSave,
      },
    };
    return Card(
      child: Padding(
        padding: EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Client capabilities',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh capabilities',
                  onPressed: _capabilitiesLoading ? null : _loadCapabilities,
                  icon: Icon(Icons.refresh),
                ),
              ],
            ),
            if (_capabilitiesLoading) LinearProgressIndicator(),
            if (_capabilitiesError != null) Text('Error: $_capabilitiesError'),
            for (final e in entries.entries)
              Row(
                children: [
                  Expanded(child: Text(e.key)),
                  Text(
                    e.value == null ? 'unknown' : (e.value! ? 'yes' : 'no'),
                    key: Key('cap-${e.key}'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Example JSON data that could come from your server
  Map<String, dynamic> getExampleRegistrationJson() {
    return {
      "challenge": "example-challenge-from-server",
      "rp": {"name": "My App", "id": _rpId},
      "user": {
        "id": "dXNlci0xMjM",
        "name": "user@example.com",
        "displayName": "John Doe",
      },
      "pubKeyCredParams": [
        {"alg": -7, "type": "public-key"},
        {"alg": -257, "type": "public-key"},
      ],
      "timeout": 60000,
      "attestation": "none",
      "authenticatorSelection": {
        "residentKey": "preferred",
        "userVerification": "required",
        "requireResidentKey": false,
        "authenticatorAttachment": "platform",
      },
      "extensions": {"credProps": true},
    };
  }

  /// Example authentication JSON data
  Map<String, dynamic> getExampleAuthenticationJson() {
    return {
      "challenge": "auth-challenge-from-server",
      "rpId": _rpId,
      "allowCredentials": [
        {
          "id": "example-credential-id",
          "type": "public-key",
          "transports": ["internal", "hybrid"],
        },
      ],
      "timeout": 60000,
      "userVerification": "required",
    };
  }
}
