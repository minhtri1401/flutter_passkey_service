@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_passkey_service/flutter_passkey_service_platform_interface.dart';
import 'package:flutter_passkey_service/flutter_passkey_service_web.dart';
import 'package:flutter_passkey_service/pigeons/messages.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

void main() {
  test('registerWith installs the web implementation', () {
    FlutterPasskeyServiceWeb.registerWith(webPluginRegistrar);
    expect(
      FlutterPasskeyServicePlatform.instance,
      isA<FlutterPasskeyServiceWeb>(),
    );
  });

  test(
    'register throws platformNotSupported without PublicKeyCredential',
    () async {
      final original = globalContext['PublicKeyCredential'];
      globalContext['PublicKeyCredential'] = null;
      addTearDown(() => globalContext['PublicKeyCredential'] = original);
      FlutterPasskeyServiceWeb.registerWith(webPluginRegistrar);
      await expectLater(
        FlutterPasskeyServicePlatform.instance.register(
          RegisterGenerateOptionData(
            challenge: 'c',
            rp: RegisterGenerateOptionRp(name: 'x', id: 'localhost'),
            user: RegisterGenerateOptionUser(id: 'u', name: 'n'),
            pubKeyCredParams: [],
            attestation: 'none',
            excludeCredentials: [],
            extensions: RegisterGenerateOptionExtension(credProps: false),
          ),
        ),
        throwsA(
          isA<PasskeyException>().having(
            (e) => e.errorType,
            'errorType',
            PasskeyErrorType.platformNotSupported,
          ),
        ),
      );
    },
  );
}
