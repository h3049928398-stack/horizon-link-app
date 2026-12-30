import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' show StringCharacters;

import 'horizon_game.dart';
import 'vehicle_details.dart';

enum Kind { tune, livery }

enum TuneType {
  drift('漂移'),
  rain('雨天'),
  general('通用'),
  rally('拉力'),
  wangan('湾岸'),
  drag('直线'),
  offroad('越野'),
  circuit('赛道');

  const TuneType(this.label);
  final String label;

  static TuneType? parse(Object? value) {
    for (final type in values) {
      if (type.name == value) return type;
    }
    return null;
  }
}

enum Review { pending, approved, rejected, removed, withdrawn }

enum AuthorBadge {
  officialCreator('官方创作者'),
  tuner('推荐调校师'),
  liveryArtist('推荐涂装师');

  const AuthorBadge(this.label);
  final String label;
}

enum NameReview { pending, approved, rejected }

typedef PublicAuthor = ({String displayName, Set<AuthorBadge> badges});
typedef NameRequest = ({String displayName, NameReview state});
typedef AuthorProfile = ({PublicAuthor public, NameRequest? nameRequest});

enum CodeType {
  shareCode, gamertag;

  String? normalize(String text) {
    if (this == shareCode) return Rules.code(text);
    final id = text.trim();
    return Rules.validDisplayName(id) ? id : null;
  }
}

enum Reason { invalid, rights, inappropriate }

enum WorkshopError implements Exception {
  gameIdUnavailable,
  auth,
  invalid,
  conflict,
  stale,
  forbidden,
  unavailable,
  missing,
  rateLimited,
}

abstract final class Rules {
  static const custom = 'custom';
  static int maxPi(HorizonGame game, String grade) {
    final grades = VehicleConfiguration.classLabels(game);
    final limits = game == HorizonGame.fh5
        ? const [500, 600, 700, 800, 900, 998, 999]
        : const [400, 500, 600, 700, 800, 900, 998, 999];
    return limits[grades.indexOf(grade)];
  }

  static String? gradeForPi(HorizonGame game, int? pi) {
    if (pi == null || pi < 1 || pi > 999) return null;
    for (final grade in VehicleConfiguration.classLabels(game)) {
      if (pi <= maxPi(game, grade)) return grade;
    }
    return null;
  }

  static List<String> performanceOptions(HorizonGame game) => [
    ...VehicleConfiguration.classLabels(game),
    custom,
  ];
  static const playerName = 30,
      title = 30,
      description = 300,
      images = 3,
      maxBytes = 5 * 1024 * 1024,
      edge = 1920;
  static final phone = RegExp(r'^1[3-9]\d{9}$');
  static String? code(String text) {
    final digits = text.replaceAll(RegExp(r'[\s-]'), '');
    return RegExp(r'^\d{9}$').hasMatch(digits) ? digits : null;
  }

  static final _markup = RegExp(
    r'[<>]|[a-z][a-z0-9+.-]*://|www\.|[\w-]+\.[a-z]{2,}\b|(?:\d{1,3}\.){3}\d{1,3}|\]\(|mailto:|javascript:|[\x00-\x08\x0b-\x1f]',
    caseSensitive: false,
  );
  static bool plain(String text, int max) =>
      text.characters.length <= max && !_markup.hasMatch(text);
  static bool validDisplayName(String value) =>
      value.trim().isNotEmpty &&
      !RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]').hasMatch(value) &&
      plain(value, playerName);

  static String requestId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

enum PhotoSize {
  thumb(480, 50),
  preview(1080, 200),
  hd(Rules.edge, 500);

  const PhotoSize(this.edge, this.kib);
  final int edge, kib;
  int get limit => kib * 1024;
}

class Preview {
  final Map<PhotoSize, Uint8List>? variants;
  final Future<Uint8List> Function()? thumbnail, hd;

  Preview.local(Map<PhotoSize, Uint8List> files)
    : variants = Map.unmodifiable(files),
      thumbnail = null,
      hd = null,
      bytes = files[PhotoSize.preview],
      id = null,
      url = null,
      load = null;
  const Preview.remote(this.id, this.url, {this.load, this.thumbnail, this.hd})
    : variants = null,
      bytes = null;
  final Future<Uint8List> Function()? load;
  final Uint8List? bytes;
  final String? id;
  final Uri? url;
}

class Draft {
  Draft({
    required this.game,
    required this.kind,
    required this.ordinal,
    required this.name,
    required this.code,
    this.codeType = CodeType.shareCode,
    required this.authorized,
    this.description = '',
    this.pi,
    this.tuneType,
    this.performance,
    this.gamertag,
    List<Preview> images = const [],
  }) : images = List.unmodifiable(images);
  final HorizonGame game;
  final Kind kind;
  final int ordinal;
  final String name, code, description;
  final CodeType codeType;
  final bool authorized;
  final TuneType? tuneType;
  final int? pi;
  final String? performance, gamertag;
  final List<Preview> images;

  bool get valid =>
      authorized &&
      ordinal > 0 &&
      name.trim().isNotEmpty &&
      Rules.plain(name, Rules.title) &&
      !name.contains('\n') &&
      Rules.plain(description, Rules.description) &&
      codeType.normalize(code) == code &&
      (gamertag == null ||
          (gamertag!.trim().isNotEmpty &&
              !gamertag!.contains('\n') &&
              Rules.plain(gamertag!, Rules.playerName))) &&
      ((kind == Kind.livery && tuneType == null && performance == null) ||
          (kind == Kind.tune &&
              tuneType != null &&
              Rules.performanceOptions(game).contains(performance) &&
              (performance != Rules.custom || pi != null))) &&
      (pi == null || kind == Kind.tune && pi! >= 1 && pi! <= 999) &&
      images.length <= Rules.images &&
      images.every(
        (p) => p.bytes != null
            ? PhotoSize.values.every((size) {
                final file = p.variants?[size];
                return file != null &&
                    file.length >= 20 &&
                    file.length <= size.limit &&
                    String.fromCharCodes(file, 0, 4) == 'RIFF' &&
                    String.fromCharCodes(file, 8, 12) == 'WEBP';
              })
            : p.id != null && (p.load != null || p.url?.scheme == 'https'),
      );
  Map<String, Object?> fields(List<String> imageIds) => {
    'game': game.name,
    'kind': kind.name,
    'ordinal': ordinal,
    'name': name,
    'code': code,
    if (codeType == CodeType.gamertag) 'codeType': codeType.name,
    'description': description,
    'authorized': authorized,
    'pi': pi,
    if (kind == Kind.tune) 'tuneType': tuneType?.name,
    'performance': performance,
    'gamertag': gamertag,
    'imageIds': imageIds,
  };
}

class Work {
  const Work(
    this.id,
    this.draft,
    this.author,
    this.state,
    this.revision, {
    this.recommended = false,
    this.authorProfile,
    this.publishedAt,
    this.reason,
  });
  final String id, author;
  final bool recommended;
  final PublicAuthor? authorProfile;
  String get displayAuthor => authorProfile?.displayName ?? author;
  final Draft draft;
  final Review state;
  final int revision;
  final DateTime? publishedAt;
  final String? reason;
  bool get visible => state == Review.approved && publishedAt != null;
}

class WorkQuery {
  const WorkQuery(
    this.game,
    this.kind, {
    this.ordinal,
    this.brand,
    this.tuneType,
    this.performance,
    this.search = '',
    this.limit = 20,
  }) : mine = false;
  const WorkQuery.mine()
    : mine = true,
      limit = 20,
      game = null,
      kind = null,
      ordinal = null,
      brand = null,
      tuneType = null,
      performance = null,
      search = '';
  final bool mine;
  final int limit;
  final HorizonGame? game;
  final Kind? kind;
  final int? ordinal;
  final TuneType? tuneType;
  final String? brand, performance;
  final String search;
}

typedef WorkPage = ({List<Work> items, String? next});
