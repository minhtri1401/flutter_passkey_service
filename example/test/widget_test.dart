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
}

void main() {
  final original = FlutterPasskeyServicePlatform.instance;

  tearDown(() => FlutterPasskeyServicePlatform.instance = original);

  testWidgets('renders capabilities, conditional button and toggle', (
    tester,
  ) async {
    FlutterPasskeyServicePlatform.instance = _FakePlatform();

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
  });
}
