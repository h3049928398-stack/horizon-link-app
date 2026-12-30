import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/horizon_game.dart';
import '../core/car_catalog.dart';
import '../core/workshop.dart';
import 'workshop_transport.dart'
    if (dart.library.io) 'workshop_transport_io.dart';

part 'workshop_http.dart';

WorkshopApi? workshopService() {
  const https = bool.fromEnvironment('WORKSHOP_HTTPS');
  const local = bool.fromEnvironment('WORKSHOP_LOCAL');
  const mock = bool.fromEnvironment('WORKSHOP_MOCK');
  if ([https, local, mock].where((v) => v).length != 1) return null;
  if (https) return kIsWeb ? null : HttpWorkshopApi._();
  if (!kDebugMode) return null;
  if (local) {
    return kIsWeb ? null : HttpWorkshopApi._(local: true);
  }
  return WorkshopMock();
}

/// The adapter owns credentials, refresh, private uploads and retry keys.
/// Never expose phone numbers or credentials in a Work.
abstract interface class WorkshopApi implements Listenable {
  String? get author;
  void dispose();
  Future<bool> available();
  bool get signedIn;
  Future<void> send(String phone);
  Future<void> login(String phone, String otp);
  Future<void> refresh();
  Future<void> logout();
  Future<void> cancelAccount();
  Future<AuthorProfile> profile();
  Future<AuthorProfile> requestDisplayName(String name);
  Future<WorkPage> list(WorkQuery query, {String? cursor});
  Future<Work> detail(String id);
  Future<Work> ownDetail(String id);
  Future<Work> save(Draft draft, String requestId, {Work? previous});
  Future<void> withdraw(Work work);
  Future<void> delete(Work work);
  Future<void> report(String id, Reason reason, String requestId);
}

class WorkshopMock extends ChangeNotifier implements WorkshopApi {
  @override
  String? get author => signedIn ? _owner : null;
  WorkshopMock() {
    if (!kDebugMode) throw WorkshopError.unavailable;
    for (final game in HorizonGame.values) {
      for (final kind in Kind.values) {
        final id = Rules.requestId();
        _works[id] = Work(
          id,
          Draft(
            game: game,
            kind: kind,
            ordinal: 247,
            name: kind == Kind.tune ? '山路抓地' : '海岸蓝',
            code: kind == Kind.tune ? '012345678' : '123456789',
            authorized: true,
            gamertag: 'DemoDriver',
            tuneType: kind == Kind.tune ? TuneType.circuit : null,
            performance: kind == Kind.tune ? 'S1' : null,
            pi: kind == Kind.tune ? 900 : null,
          ),
          _owner,
          Review.approved,
          1,
          recommended: kind == Kind.tune,
          publishedAt: DateTime.utc(2026, 12, 10),
        );
      }
    }
  }
  final _works = <String, Work>{};
  final _receipts = <String, (String, Work)>{};
  final _reports = <String, (String, Reason)>{};
  static const _owner = 'Demo-01';
  String _displayName = _owner;
  NameRequest? _nameRequest;
  PublicAuthor get _publicAuthor => (
    displayName: _displayName,
    badges: const {
      AuthorBadge.officialCreator,
      AuthorBadge.tuner,
      AuthorBadge.liveryArtist,
    },
  );

  @override
  Future<AuthorProfile> profile() async {
    _require();
    return (public: _publicAuthor, nameRequest: _nameRequest);
  }

  @override
  Future<AuthorProfile> requestDisplayName(String name) async {
    _require();
    final value = name.trim();
    if (!Rules.validDisplayName(value) || value == _displayName) {
      throw WorkshopError.invalid;
    }
    if (_nameRequest?.state == NameReview.pending &&
        _nameRequest?.displayName == value) {
      return profile();
    }
    if (_nameRequest?.state == NameReview.pending) throw WorkshopError.conflict;
    _nameRequest = (displayName: value, state: NameReview.pending);
    return profile();
  }

  @visibleForTesting
  void reviewName({required bool approved}) {
    final request = _nameRequest;
    if (request == null || request.state != NameReview.pending) {
      throw StateError('No pending name request');
    }
    if (approved) _displayName = request.displayName;
    _nameRequest = (
      displayName: request.displayName,
      state: approved ? NameReview.approved : NameReview.rejected,
    );
  }

  Work _project(Work work) => Work(
    work.id,
    work.draft,
    work.author,
    work.state,
    work.revision,
    recommended: work.recommended,
    reason: work.reason,
    publishedAt: work.publishedAt,
    authorProfile: _publicAuthor,
  );

  bool _sent = false, _active = false, _closed = false;
  @override
  bool get signedIn => _active;
  @override
  Future<bool> available() async => !_closed;
  @override
  Future<void> send(String phone) async {
    if (_closed || phone != '13800000000') throw WorkshopError.invalid;
    _sent = true;
  }

  @override
  Future<void> login(String phone, String otp) async {
    if (!_sent || phone != '13800000000' || otp != '123456') {
      throw WorkshopError.invalid;
    }
    _sent = false;
    _active = true;
    notifyListeners();
  }

  void _require() {
    if (!signedIn) throw WorkshopError.auth;
  }

  @override
  Future<void> refresh() async => _require();
  @override
  Future<void> logout() async {
    _sent = false;
    _active = false;
    notifyListeners();
  }

  @override
  Future<void> cancelAccount() async {
    _require();
    _closed = true;
    _works.clear();
    _receipts.clear();
    _reports.clear();
    _nameRequest = null;
    await logout();
  }

  @override
  Future<WorkPage> list(WorkQuery query, {String? cursor}) async {
    if (query.mine) _require();
    final catalog = query.brand == null
        ? null
        : await CarCatalog.load(query.game!);
    final needle = query.search.trim().toLowerCase();
    final rows = _works.values.toList().reversed.where((w) {
      if (query.mine) return w.author == _owner;
      final d = w.draft;
      return w.visible &&
          d.game == query.game &&
          (query.brand == null || catalog?[d.ordinal]?.brand == query.brand) &&
          d.kind == query.kind &&
          (query.tuneType == null || d.tuneType == query.tuneType) &&
          (query.performance == null || d.performance == query.performance) &&
          (query.ordinal == null || query.ordinal == d.ordinal) &&
          (d.name.toLowerCase().contains(needle) ||
              (d.codeType == CodeType.gamertag
                  ? d.code.toLowerCase().contains(needle)
                  : d.code.contains(Rules.code(needle) ?? needle)));
    }).toList();
    final start = cursor == null ? 0 : int.parse(cursor);
    final size = query.limit;
    return (
      items: rows.skip(start).take(size).map(_project).toList(),
      next: start + size < rows.length ? (start + size).toString() : null,
    );
  }

  @override
  Future<Work> detail(String id) async {
    final work = _works[id];
    if (work == null || !work.visible) throw WorkshopError.missing;
    return _project(work);
  }

  @override
  Future<Work> ownDetail(String id) async => _mine(id);

  Work _mine(String id) {
    _require();
    final work = _works[id];
    if (work == null || work.author != _owner) throw WorkshopError.missing;
    return _project(work);
  }

  Work _owned(Work w) {
    final current = _mine(w.id);
    if (current.revision != w.revision) throw WorkshopError.conflict;
    return current;
  }

  @override
  Future<Work> save(Draft draft, String requestId, {Work? previous}) async {
    _require();
    if (!draft.valid || !RegExp(r'^[0-9a-f]{32}$').hasMatch(requestId)) {
      throw WorkshopError.invalid;
    }
    final cars = await CarCatalog.load(draft.game);
    _require();
    if (cars[draft.ordinal] == null) throw WorkshopError.invalid;
    final payload = jsonEncode([
      previous?.id,
      previous?.revision,
      draft.fields([
        for (final p in draft.images) p.id ?? base64Encode(p.bytes!),
      ]),
    ]);
    final receipt = _receipts[requestId];
    if (receipt != null) {
      if (receipt.$1 != payload) throw WorkshopError.conflict;
      return _project(receipt.$2);
    }
    if (previous != null && _owned(previous).state == Review.removed) {
      throw WorkshopError.conflict;
    }
    if (_works.values.any(
      (w) =>
          w.id != previous?.id &&
          w.author == _owner &&
          (w.visible || w.state == Review.pending) &&
          w.draft.game == draft.game &&
          w.draft.kind == draft.kind &&
          draft.codeType == CodeType.shareCode &&
          w.draft.codeType == draft.codeType &&
          w.draft.code == draft.code,
    )) {
      throw WorkshopError.conflict;
    }
    final id = previous?.id ?? Rules.requestId();
    final result = Work(
      id,
      draft,
      _owner,
      Review.pending,
      (previous?.revision ?? 0) + 1,
    );
    _works.remove(id);
    _works[id] = result;
    _receipts[requestId] = (payload, result);
    return _project(result);
  }

  @override
  Future<void> withdraw(Work work) async {
    final w = _owned(work);
    if (w.state != Review.pending && w.state != Review.approved) {
      throw WorkshopError.conflict;
    }
    _works.remove(w.id);
    _works[w.id] = Work(
      w.id,
      w.draft,
      w.author,
      Review.withdrawn,
      w.revision + 1,
    );
  }

  @override
  Future<void> delete(Work work) async {
    if (_owned(work).state != Review.withdrawn) throw WorkshopError.conflict;
    _works.remove(work.id);
    _receipts.removeWhere((_, r) => r.$2.id == work.id);
  }

  @override
  Future<void> report(String id, Reason reason, String requestId) async {
    await detail(id);
    if (_reports.putIfAbsent(requestId, () => (id, reason)) != (id, reason)) {
      throw WorkshopError.conflict;
    }
  }
}
