import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'weekly_platform.dart' as platform;

enum AndroidUpdateChannel { standalone, vivo, disabled }

class UpdateSource {
  const UpdateSource(this.name, this.url, this.priority, this.redirectHosts);

  final String name;
  final Uri url;
  final int priority;
  final List<String> redirectHosts;

  static UpdateSource? parse(Object? value) {
    if (value is! Map || value['enabled'] is! bool) {
      throw const FormatException('Invalid download source');
    }
    if (value['enabled'] == false) return null;
    final name = value['id'];
    final url = Uri.tryParse(
      value['url'] is String ? value['url'] as String : '',
    );
    final priority = value['priority'];
    final redirects = value['redirectHosts'] ?? const [];
    final validOrigin = switch (name) {
      'atomgit' =>
        url != null &&
            ((url.host == 'api.atomgit.com' &&
                    url.path.startsWith('/api/v5/repos/') &&
                    url.path.contains('/attach_files/') &&
                    url.path.endsWith('/download')) ||
                (['atomgit.com', 'gitcode.com'].contains(url.host) &&
                    url.path.contains('/releases/download/'))),
      'gitee' =>
        url?.host == 'gitee.com' &&
            (url!.path.contains('/releases/download/') ||
                (url.path.contains('/attach_files/') &&
                    url.path.endsWith('/download'))),
      _ => false,
    };
    if (!validOrigin ||
        url == null ||
        url.scheme != 'https' ||
        url.port != 443 ||
        url.userInfo.isNotEmpty ||
        url.hasQuery ||
        url.hasFragment ||
        priority is! int ||
        priority < 0 ||
        redirects is! List ||
        redirects.length > 8 ||
        redirects.any(
          (host) =>
              host is! String ||
              !RegExp(r'^[a-z0-9][a-z0-9.-]*\.[a-z]{2,}$').hasMatch(host),
        )) {
      throw const FormatException('Invalid download source');
    }
    return UpdateSource(
      name as String,
      url,
      priority,
      redirects.cast<String>(),
    );
  }
}

class AppUpdate {
  const AppUpdate(
    this.version, {
    this.notes = '',
    this.bytes,
    this.sha256,
    this.sources = const [],
    this.store = false,
    this.managed = false,
  });

  final String version;
  final String notes;
  final int? bytes;
  final String? sha256;
  final List<UpdateSource> sources;
  final bool store;
  final bool managed;
}

const _weeklyUrl = String.fromEnvironment('WEEKLY_CONTENT_URL');

Future<String?> checkAppVersion(
  String installed, {
  String weeklyUrl = _weeklyUrl,
  Future<String> Function(Uri) fetch = platform.fetchWeekly,
}) async => (await checkAppUpdate(
  installed,
  weeklyUrl: weeklyUrl,
  fetch: fetch,
))?.version;

Future<AppUpdate?> checkAppUpdate(
  String installed, {
  AndroidUpdateChannel? channel,
  String weeklyUrl = _weeklyUrl,
  Future<String> Function(Uri) fetch = platform.fetchWeekly,
}) async {
  final current = _versionParts(installed);
  final base = Uri.parse(weeklyUrl);
  if (base.scheme != 'https' || base.host.isEmpty || base.userInfo.isNotEmpty) {
    throw const FormatException('Invalid content URL');
  }
  final target = switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => throw UnsupportedError('Mobile builds only'),
  };
  final json = jsonDecode(await fetch(base.resolve('app-version.json')));
  if (json is! Map) throw const FormatException('Invalid version manifest');

  if (target == 'android' &&
      channel != null &&
      channel != AndroidUpdateChannel.disabled) {
    final channels = json['androidUpdates'];
    if (channels != null && channels is! Map) {
      throw const FormatException('Invalid Android channels');
    }
    final entry = (channels as Map?)?[channel.name];
    if (entry != null) {
      if (entry is! Map || entry['enabled'] is! bool) {
        throw const FormatException('Invalid Android channel');
      }
      if (entry['enabled'] == false) return null;
      final version = entry['version'];
      final notes = entry['notes'];
      final bytes = entry['bytes'];
      if (version is! String ||
          notes is! String ||
          notes.length > 12000 ||
          (bytes != null && (bytes is! int || bytes <= 0))) {
        throw const FormatException('Invalid Android release');
      }
      final remote = _versionParts(version);
      if (remote.last <= current.last || _compareParts(remote, current) < 0) {
        return null;
      }
      if (channel == AndroidUpdateChannel.vivo) {
        return AppUpdate(
          version,
          notes: notes,
          bytes: bytes as int?,
          store: true,
          managed: true,
        );
      }
      final hash = entry['sha256'];
      final entries = entry['sources'];
      if (bytes is! int ||
          bytes > 2147483648 ||
          hash is! String ||
          !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash) ||
          entries is! List ||
          entries.length > 2) {
        throw const FormatException('Invalid Android APK metadata');
      }
      final sources = entries.map(UpdateSource.parse).nonNulls.toList()
        ..sort((left, right) {
          final order = left.priority.compareTo(right.priority);
          return order == 0 ? left.name.compareTo(right.name) : order;
        });
      if (sources.map((source) => source.name).toSet().length !=
          sources.length) {
        throw const FormatException('Duplicate download source');
      }
      return AppUpdate(
        version,
        notes: notes,
        bytes: bytes,
        sha256: hash.toLowerCase(),
        sources: List.unmodifiable(sources),
        managed: true,
      );
    }
    // Store versions are only announced once this channel is publicly available.
    if (channel == AndroidUpdateChannel.vivo) return null;
  }

  final latest = json[target];
  if (latest is! String)
    throw const FormatException('Missing platform version');
  final remote = _versionParts(latest);
  return _compareParts(remote, current) > 0 ? AppUpdate(latest) : null;
}

int _compareParts(List<int> left, List<int> right) {
  for (var i = 0; i < left.length; i++) {
    final order = left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return 0;
}

List<int> _versionParts(String value) {
  if (!RegExp(r'^\d+\.\d+\.\d+\+\d+$').hasMatch(value)) {
    throw const FormatException('Expected major.minor.patch+build');
  }
  return value.split(RegExp(r'[.+]')).map(int.parse).toList();
}
