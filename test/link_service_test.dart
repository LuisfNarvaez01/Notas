import 'package:flutter_test/flutter_test.dart';
import 'package:hilva/services/link_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('extracts URLs and detects social/code platforms accurately', () {
    expect(
      LinkService.extractUrl('Mira este reel https://www.instagram.com/reel/ABC123/!'),
      'https://www.instagram.com/reel/ABC123/',
    );
    expect(
      LinkService.detectPlatform('https://vm.tiktok.com/ZM123/'),
      LinkPlatform.tiktok,
    );
    expect(
      LinkService.detectPlatform('https://www.instagram.com/reel/ABC123/'),
      LinkPlatform.instagram,
    );
    expect(
      LinkService.detectPlatform('https://fb.watch/xyz/'),
      LinkPlatform.facebook,
    );
    expect(
      LinkService.detectPlatform('https://youtu.be/dQw4w9WgXcQ'),
      LinkPlatform.youtube,
    );
    expect(
      LinkService.detectPlatform('https://github.com/flutter/flutter'),
      LinkPlatform.github,
    );
  });

  test('parses YouTube oEmbed metadata', () async {
    final service = LinkService(
      client: MockClient((req) async {
        expect(req.url.host, 'www.youtube.com');
        return http.Response(
          '{"title":"Arquitectura limpia en Flutter","author_name":"DevChannel","thumbnail_url":"https://img.example.com/t.jpg"}',
          200,
        );
      }),
    );
    final meta = await service.fetchMetadata('https://youtu.be/abc123');
    expect(meta.accessible, isTrue);
    expect(meta.platform, LinkPlatform.youtube);
    expect(meta.title, 'Arquitectura limpia en Flutter');
    expect(meta.author, 'DevChannel');
    service.dispose();
  });

  test('parses OpenGraph HTML and marks login walls inaccessible', () async {
    final ogService = LinkService(
      client: MockClient((_) async {
        return http.Response(
          '<html><head><meta property="og:title" content="SQLite &amp; FTS5" /><meta property="og:description" content="Guía rápida de búsqueda local." /></head><body><article><p>Usa índices locales para responder en milisegundos sin conexión.</p></article></body></html>',
          200,
          headers: {'content-type': 'text/html; charset=utf-8'},
        );
      }),
    );
    final webMeta = await ogService.fetchMetadata('https://example.com/sqlite');
    expect(webMeta.accessible, isTrue);
    expect(webMeta.title, 'SQLite & FTS5');
    expect(webMeta.description, 'Guía rápida de búsqueda local.');
    ogService.dispose();

    final wallService = LinkService(
      client: MockClient((_) async {
        return http.Response(
          '<html><head><title>Instagram</title></head><body>Inicia sesión</body></html>',
          200,
        );
      }),
    );
    final igMeta = await wallService.fetchMetadata('https://www.instagram.com/reel/xyz/');
    expect(igMeta.accessible, isFalse);
    expect(igMeta.platform, LinkPlatform.instagram);
    wallService.dispose();
  });
}
