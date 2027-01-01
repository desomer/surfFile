import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/services/figma_frame_reader.dart';

void main() {
  final reference = FigmaNodeReference.fromUrl(
    'https://www.figma.com/design/MainKey/branch/BranchKey/Workspace?node-id=12-34',
  );

  test('ne tente pas de rendre un fichier sans nœud', () async {
    final client = MockClient((_) => fail('Aucune requête attendue'));
    addTearDown(client.close);

    await expectLater(
      FigmaFrameReader(client: client).read(
        FigmaNodeReference.fromUrl('https://www.figma.com/design/MainKey'),
        token: 'test-token',
      ),
      throwsA(
        isA<FigmaReadException>().having(
          (error) => error.message,
          'message',
          contains('node-id'),
        ),
      ),
    );
  });

  test('signale un export impossible pour le nœud demandé', () async {
    final client = MockClient(
      (_) async => http.Response('{"images":{"12:34":null}}', 200),
    );
    addTearDown(client.close);

    await expectLater(
      FigmaFrameReader(client: client).read(reference, token: 'test-token'),
      throwsA(
        isA<FigmaReadException>().having(
          (error) => error.message,
          'message',
          contains('ne peut pas rendre ce nœud'),
        ),
      ),
    );
  });

  test(
    'distingue un jeton expiré des droits insuffisants sur la frame',
    () async {
      for (final (status, body, tokenRejected) in [
        (401, '', true),
        (403, '{"status":403,"err":"Invalid token"}', true),
        (403, '{"status":403,"err":"Token has expired"}', true),
        (403, '{"status":403,"err":"Permission denied"}', false),
        (403, '', false),
        (429, '', false),
      ]) {
        final client = MockClient((_) async => http.Response(body, status));
        addTearDown(client.close);
        await expectLater(
          FigmaFrameReader(client: client).read(reference, token: 'test-token'),
          throwsA(
            isA<FigmaReadException>().having(
              (error) => error.tokenRejected,
              'tokenRejected ($status $body)',
              tokenRejected,
            ),
          ),
        );
      }
    },
  );

  test('refuse une redirection et une URL de rendu hors Figma', () async {
    for (final response in [
      http.Response('', 302, headers: {'location': 'https://example.com/'}),
      http.Response(
        '{"images":{"12:34":"https://figma-alpha-api.s3.example.com/image.png"}}',
        200,
      ),
    ]) {
      var attempts = 0;
      final client = MockClient.streaming((request, _) async {
        attempts++;
        expect(request.url.host, 'api.figma.com');
        expect(request.followRedirects, isFalse);
        return http.StreamedResponse(
          Stream.value(response.bodyBytes),
          response.statusCode,
          headers: response.headers,
        );
      });
      addTearDown(client.close);

      await expectLater(
        FigmaFrameReader(client: client).read(reference, token: 'test-token'),
        throwsA(isA<FigmaReadException>()),
      );
      expect(attempts, 1);
    }
  });
}
