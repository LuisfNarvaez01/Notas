import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

enum LinkPlatform { tiktok, instagram, facebook, youtube, x, github, web }

extension LinkPlatformInfo on LinkPlatform {
  String get label {
    switch (this) {
      case LinkPlatform.tiktok:
        return 'TikTok';
      case LinkPlatform.instagram:
        return 'Instagram';
      case LinkPlatform.facebook:
        return 'Facebook';
      case LinkPlatform.youtube:
        return 'YouTube';
      case LinkPlatform.x:
        return 'X';
      case LinkPlatform.github:
        return 'GitHub';
      case LinkPlatform.web:
        return 'Web';
    }
  }

  IconData get icon {
    switch (this) {
      case LinkPlatform.tiktok:
        return Icons.music_video_rounded;
      case LinkPlatform.instagram:
        return Icons.photo_camera_outlined;
      case LinkPlatform.facebook:
        return Icons.public_rounded;
      case LinkPlatform.youtube:
        return Icons.play_circle_outline_rounded;
      case LinkPlatform.x:
        return Icons.alternate_email_rounded;
      case LinkPlatform.github:
        return Icons.code_rounded;
      case LinkPlatform.web:
        return Icons.language_rounded;
    }
  }
}

class LinkMetadata {
  final String url;
  final LinkPlatform platform;
  final String domain;
  final String? title;
  final String? author;
  final String? description;
  final String? snippet;
  final String? thumbnailUrl;
  final bool accessible;
  final String fetchedAt;

  const LinkMetadata({
    required this.url,
    required this.platform,
    required this.domain,
    this.title,
    this.author,
    this.description,
    this.snippet,
    this.thumbnailUrl,
    required this.accessible,
    required this.fetchedAt,
  });

  Map<String, dynamic> toJson() => {
    'url': url,
    'platform': platform.name,
    'domain': domain,
    'title': title,
    'author': author,
    'description': description,
    'snippet': snippet,
    'thumbnailUrl': thumbnailUrl,
    'accessible': accessible,
    'fetchedAt': fetchedAt,
  };

  factory LinkMetadata.fromJson(Map<String, dynamic> json) {
    final rawPlatform = json['platform'] as String?;
    final platform = LinkPlatform.values.firstWhere(
      (p) => p.name == rawPlatform,
      orElse: () => LinkService.detectPlatform(json['url'] as String? ?? ''),
    );
    return LinkMetadata(
      url: json['url'] as String? ?? '',
      platform: platform,
      domain: json['domain'] as String? ?? '',
      title: json['title'] as String?,
      author: json['author'] as String?,
      description: json['description'] as String?,
      snippet: json['snippet'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      accessible: json['accessible'] == true,
      fetchedAt: json['fetchedAt'] as String? ?? '',
    );
  }
}

class LinkService {
  LinkService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  static const _timeout = Duration(seconds: 10);
  static const _maxBytes = 256 * 1024;

  static final _urlRegex = RegExp(
    r'https?://[^\s<>\]\)"\u0027]+',
    caseSensitive: false,
  );

  static String? extractUrl(String text) {
    final match = _urlRegex.firstMatch(text);
    if (match == null) return null;
    var url = match.group(0)!;
    while (url.isNotEmpty && '.,;:!?'.contains(url[url.length - 1])) {
      url = url.substring(0, url.length - 1);
    }
    return Uri.tryParse(url)?.hasScheme == true ? url : null;
  }

  static LinkPlatform detectPlatform(String url) {
    final host = (Uri.tryParse(url)?.host ?? '').toLowerCase();
    if (host.contains('tiktok.com')) return LinkPlatform.tiktok;
    if (host.contains('instagram.com') || host.contains('instagr.am')) {
      return LinkPlatform.instagram;
    }
    if (host.contains('facebook.com') ||
        host.contains('fb.watch') ||
        host == 'fb.com' ||
        host.endsWith('.fb.com')) {
      return LinkPlatform.facebook;
    }
    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      return LinkPlatform.youtube;
    }
    if (host == 'x.com' ||
        host.endsWith('.x.com') ||
        host.contains('twitter.com')) {
      return LinkPlatform.x;
    }
    if (host.contains('github.com')) return LinkPlatform.github;
    return LinkPlatform.web;
  }

  Future<LinkMetadata> fetchMetadata(String rawUrl) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final parsed = Uri.tryParse(rawUrl);
    final domain = (parsed?.host ?? '').replaceFirst(RegExp(r'^www\.'), '');
    final platform = detectPlatform(rawUrl);
    if (parsed == null || !parsed.hasScheme) {
      return LinkMetadata(
        url: rawUrl,
        platform: platform,
        domain: domain,
        accessible: false,
        fetchedAt: now,
      );
    }

    try {
      if (platform == LinkPlatform.youtube) {
        final oembed = await _fetchOembed(
          Uri.https('www.youtube.com', '/oembed', {
            'url': rawUrl,
            'format': 'json',
          }),
          rawUrl,
          platform,
          domain,
          now,
        );
        if (oembed != null) return oembed;
      }

      if (platform == LinkPlatform.tiktok) {
        final resolvedUrl = await _resolveRedirect(parsed);
        final oembed = await _fetchOembed(
          Uri.https('www.tiktok.com', '/oembed', {'url': resolvedUrl}),
          rawUrl,
          platform,
          domain,
          now,
        );
        if (oembed != null) return oembed;
      }

      return await _fetchHtmlMeta(parsed, rawUrl, platform, domain, now);
    } catch (_) {
      return LinkMetadata(
        url: rawUrl,
        platform: platform,
        domain: domain,
        accessible: false,
        fetchedAt: now,
      );
    }
  }

  Future<String> _resolveRedirect(Uri uri) async {
    if (!uri.host.startsWith('vm.') && !uri.host.startsWith('vt.')) {
      return uri.toString();
    }
    try {
      final req = http.Request('GET', uri)..followRedirects = false;
      req.headers['User-Agent'] =
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0 Mobile Safari/537.36';
      final streamed = await _client.send(req).timeout(_timeout);
      final location = streamed.headers['location'];
      await streamed.stream.drain<void>();
      if (location != null && location.startsWith('http')) {
        return location.split('?').first;
      }
    } catch (_) {}
    return uri.toString();
  }

  Future<LinkMetadata?> _fetchOembed(
    Uri endpoint,
    String originalUrl,
    LinkPlatform platform,
    String domain,
    String now,
  ) async {
    try {
      final res = await _client
          .get(endpoint, headers: {'Accept': 'application/json'})
          .timeout(_timeout);
      if (res.statusCode != 200) return null;
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final title = _cleanText(data['title'] as String?);
      final author = _cleanText(data['author_name'] as String?);
      final thumb = _cleanText(data['thumbnail_url'] as String?);
      if ((title == null || title.isEmpty) && (author == null || author.isEmpty)) {
        return null;
      }
      return LinkMetadata(
        url: originalUrl,
        platform: platform,
        domain: domain,
        title: title,
        author: author,
        thumbnailUrl: thumb,
        accessible: true,
        fetchedAt: now,
      );
    } catch (_) {
      return null;
    }
  }

  Future<LinkMetadata> _fetchHtmlMeta(
    Uri uri,
    String originalUrl,
    LinkPlatform platform,
    String domain,
    String now,
  ) async {
    final req = http.Request('GET', uri)
      ..headers['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36'
      ..headers['Accept-Language'] = 'es-ES,es;q=0.9,en;q=0.8';
    final streamed = await _client.send(req).timeout(_timeout);
    if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
      await streamed.stream.drain<void>();
      return LinkMetadata(
        url: originalUrl,
        platform: platform,
        domain: domain,
        accessible: false,
        fetchedAt: now,
      );
    }
    final bytes = <int>[];
    await for (final chunk in streamed.stream.timeout(_timeout)) {
      bytes.addAll(chunk);
      if (bytes.length >= _maxBytes) break;
    }
    String html;
    try {
      html = utf8.decode(bytes, allowMalformed: false);
    } on FormatException {
      html = latin1.decode(bytes);
    }
    final ogTitle = _metaContent(html, 'og:title') ?? _tagContent(html, 'title');
    final ogDesc =
        _metaContent(html, 'og:description') ?? _metaContent(html, 'description');
    final ogImage = _metaContent(html, 'og:image');
    final ogAuthor =
        _metaContent(html, 'author') ?? _metaContent(html, 'og:site_name');

    final title = _cleanText(ogTitle);
    final description = _cleanText(ogDesc);
    final snippet = _extractSnippet(html);

    if (_isLoginWall(platform, title, description)) {
      return LinkMetadata(
        url: originalUrl,
        platform: platform,
        domain: domain,
        accessible: false,
        fetchedAt: now,
      );
    }

    final accessible =
        (title != null && title.isNotEmpty) ||
        (description != null && description.isNotEmpty) ||
        (snippet != null && snippet.isNotEmpty);

    return LinkMetadata(
      url: originalUrl,
      platform: platform,
      domain: domain,
      title: title,
      author: _cleanText(ogAuthor),
      description: description,
      snippet: snippet,
      thumbnailUrl: _cleanText(ogImage),
      accessible: accessible,
      fetchedAt: now,
    );
  }

  static bool _isLoginWall(
    LinkPlatform platform,
    String? title,
    String? description,
  ) {
    final t = (title ?? '').trim().toLowerCase();
    final d = (description ?? '').trim().toLowerCase();
    const generic = {
      'instagram',
      'facebook',
      'log in',
      'login',
      'iniciar sesión',
      'inicia sesión o regístrate',
      'log in or sign up to view',
      'tiktok - make your day',
      'sign in',
    };
    if (t.isEmpty && d.isEmpty) return true;
    if (generic.contains(t) && d.isEmpty) return true;
    if ((platform == LinkPlatform.instagram || platform == LinkPlatform.facebook) &&
        (t == 'instagram' ||
            t == 'facebook' ||
            t.contains('inicia sesión') ||
            t.contains('log in')) &&
        d.length < 30) {
      return true;
    }
    return false;
  }

  static String? _metaContent(String html, String key) {
    final escaped = RegExp.escape(key);
    final patterns = [
      RegExp(
        '<meta[^>]+(?:property|name)=["\']$escaped["\'][^>]+content=["\']([^"\']*)["\']',
        caseSensitive: false,
      ),
      RegExp(
        '<meta[^>]+content=["\']([^"\']*)["\'][^>]+(?:property|name)=["\']$escaped["\']',
        caseSensitive: false,
      ),
    ];
    for (final rx in patterns) {
      final match = rx.firstMatch(html);
      if (match != null) return match.group(1);
    }
    return null;
  }

  static String? _tagContent(String html, String tag) {
    final rx = RegExp(
      '<$tag[^>]*>(.*?)</$tag>',
      caseSensitive: false,
      dotAll: true,
    );
    return rx.firstMatch(html)?.group(1);
  }

  static String? _extractSnippet(String html) {
    var clean = html
        .replaceAll(
          RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false, dotAll: true),
          ' ',
        )
        .replaceAll(
          RegExp(r'<style[^>]*>.*?</style>', caseSensitive: false, dotAll: true),
          ' ',
        );
    final article = _tagContent(clean, 'article');
    if (article != null) clean = article;
    final paragraphs = RegExp(r'<p[^>]*>(.*?)</p>', caseSensitive: false, dotAll: true)
        .allMatches(clean)
        .map((m) => _cleanText(m.group(1)?.replaceAll(RegExp(r'<[^>]+>'), ' ')))
        .whereType<String>()
        .where((s) => s.length >= 25)
        .take(6)
        .join(' ');
    if (paragraphs.isEmpty) return null;
    return paragraphs.length > 2500
        ? '${paragraphs.substring(0, 2500)}…'
        : paragraphs;
  }

  static String? _cleanText(String? input) {
    if (input == null) return null;
    var text = input
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    text = text.replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (m) => String.fromCharCode(int.tryParse(m.group(1)!) ?? 32),
    );
    return text.isEmpty ? null : text;
  }

  void dispose() => _client.close();
}
