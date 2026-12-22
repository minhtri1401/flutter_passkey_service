import 'package:flutter_passkey_service/flutter_passkey_service_platform_interface.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_passkey_service_example/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakePlatform extends FlutterPasskeyServicePlatform
    with MockPlatformInterfaceMixin {
  @override
  Future<ClientCapabilities> getClientCapabilities() async =>
      ClientCapabilities(
        passkeyPlatformAuthenticator: true,
        prf: false,
        securityKey: null,
      );

  String? lastSavedUsername;

  @override
  Future<void> savePassword(SavePasswordRequest request) async {
    lastSavedUsername = request.username;
  }

  String? lastUnknownCredentialId;

  @override
  Future<void> signalUnknownCredential({
    required String rpId,
    required String credentialId,
  }) async {
    lastUnknownCredentialId = credentialId;
  }
}

void main() {
  final original = FlutterPasskeyServicePlatform.instance;

  tearDown(() => FlutterPasskeyServicePlatform.instance = original);

  testWidgets('renders capabilities, conditional button and toggle', (
    tester,
  ) async {
    final fake = _FakePlatform();
    FlutterPasskeyServicePlatform.instance = fake;

    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    String valueOf(String key) =>
        tester.widget<Text>(find.byKey(Key('cap-$key'))).data!;

    expect(valueOf('passkeyPlatformAuthenticator'), 'yes');
    expect(valueOf('prf'), 'no');
    expect(valueOf('securityKey'), 'unknown');
    expect(find.text('Register conditionally'), findsOneWidget);
    expect(find.text('Use security key'), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
    expect(find.text('Sign in (password or passkey)'), findsOneWidget);
    expect(find.text('Save password'), findsOneWidget);
    expect(find.text('Signal unknown credential'), findsOneWidget);
    expect(find.text('Signal all accepted credentials'), findsOneWidget);
    expect(find.text('Signal current user details'), findsOneWidget);

    await tester.ensureVisible(find.text('Signal unknown credential'));
    await tester.tap(find.text('Signal unknown credential'));
    await tester.pumpAndSettle();
    expect(fake.lastUnknownCredentialId, 'AQID');

    await tester.enterText(find.byKey(Key('password-form-password')), 'secret');
    await tester.ensureVisible(find.text('Save password'));
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(fake.lastSavedUsername, 'user@example.com');
  });
}
