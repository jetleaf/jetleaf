import 'dart:io';

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_web/context.dart';
import 'package:web_security_app/_jetleaf/main.dart';
import 'package:web_security_app/src/support/portal_http.dart';
import 'package:web_security_app/web_security_app.dart';

Future<void> main() async {
  final app = JetleafApplication(WebSecurityApp)
    ..setApplicationType(ApplicationType.WEB)
    ..setBannerMode(BannerMode.OFF)
    ..setAotRegistrar(registerGeneratedArtifacts);
  final context = (await app.create(['--server.host=127.0.0.1', '--server.port=0']))!;
  final base = (context as ServerWebApplicationContext).getWebServer().getUri()!;
  final client = PortalClient();
  // Minted through the same code path as the runner: a token endpoint does not
  // exist, so use the runner's helper indirectly by logging the response of a
  // pre-minted token from the JWT provider pod.
  final provider = await context.getPod<dynamic>('portal.jwtTokenProvider');
  final token = provider.generateAccessToken(subject: 'alice', roles: ['ROLE_USER']) as String;
  final bearer = {'Authorization': 'Bearer $token'};
  for (final path in ['/documents/only-mine?names=alice,bob', '/documents/renamed?id=abc', '/documents/principal']) {
    final uri = Uri.parse('${base.toString().replaceAll(RegExp(r'/$'), '')}/api$path');
    final response = await client.get(uri, headers: bearer);
    print('/api$path -> ${response.status} ${response.body}');
  }
  client.close();
  await JetleafApplication.exit(context, []);
  exit(0);
}
