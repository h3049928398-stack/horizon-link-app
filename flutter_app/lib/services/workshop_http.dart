part of 'workshop.dart';

typedef _Transfer = Future<(int, Uint8List)> Function(
  String,
  Uri,
  Map<String, String>,
  Uint8List?,
  int,
);
typedef _Json = Map<String, dynamic>;
typedef _Session = ({String access, String refresh, String author});

class WorkshopThrottle implements Exception {
  const WorkshopThrottle(this.seconds);
  final int seconds;
}

class HttpWorkshopApi extends ChangeNotifier implements WorkshopApi {
  HttpWorkshopApi._({bool local = false})
    : _transfer = transfer,
      _origin = Uri.parse(
        local && kDebugMode ? 'http://127.0.0.1:4391' : 'https://ninaaa.cloud',
      ),
      _store = local
          ? null
          : const MethodChannel('horizon_link/workshop_session') {
    _restoring = _restore();
  }
  @visibleForTesting
  HttpWorkshopApi.test(this._transfer, [this._store])
    : _origin = Uri.https('example.test') {
    _restoring = _restore();
  }

  final MethodChannel? _store;
  Future<void>? _restoring;
  String? _refreshRequest;
  bool _disposed = false;

  Future<void> _restore() async {
    if (_store == null) return;
    final generation = _generation;
    try {
      final raw = await _store.invokeMethod<String>('read');
      if (raw == null || generation != _generation) return;
      final saved = jsonDecode(raw) as _Json;
      final refresh = saved['refresh'] as String;
      final requestId = saved['requestId'] as String;
      final author = saved['author'] as String;
      final data = await _call(
        'POST',
        '/auth/refresh',
        body: {'refreshToken': refresh, 'requestId': requestId},
      );
      _check(generation);
      final session = _readSession(data);
      if (session.author != author) {
        await _clear();
        return;
      }
      await _setSession(session);
    } on WorkshopError catch (e) {
      if (e == WorkshopError.auth && generation == _generation) await _clear();
    } catch (_) {
      // A transient network or storage failure must not block guest browsing.
    }
  }

  Future<void> forgetLocalSession() => _clear();

  Future<void> _setSession(_Session session) async {
    final notify = _session?.author != session.author;
    _session = session;
    _refreshRequest = Rules.requestId();
    final raw = jsonEncode({
      'refresh': session.refresh,
      'author': session.author,
      'requestId': _refreshRequest,
    });
    try {
      await _store?.invokeMethod<void>('write', raw);
    } on PlatformException {
      // This session can still run in memory.
    } on MissingPluginException {
      // Unsupported platforms have no persistent session.
    }
    if (notify && !_disposed && identical(_session, session)) notifyListeners();
  }

  final _Transfer _transfer;
  final Uri _origin;
  final _cooldowns = <String, DateTime>{};
  static const _base = '/api/horizon-link/workshop';
  _Session? _session;
  Future<void>? _rotation;
  int _generation = 0;
  String? _challenge, _phone;
  DateTime? _resend;
  final _retry = <String, ({String content, String key})>{};
  Expando<_Upload> _uploads = Expando();

  @override
  String? get author => _session?.author;
  @override
  bool get signedIn => _session != null;

  void _reset() {
    _generation++;
    _session = null;
    _refreshRequest = null;
    _rotation = null;
    _challenge = _phone = null;
    _resend = null;
    _retry.clear();
    _cooldowns.clear();
    _uploads = Expando();
  }

  @override
  void dispose() {
    _disposed = true;
    _reset();
    super.dispose();
  }

  Future<void> _clear() async {
    _reset();
    if (!_disposed) notifyListeners();
    try {
      await _store?.invokeMethod<void>('delete');
    } on PlatformException {
      // The local in-memory session is already cleared.
    } on MissingPluginException {
      // Unsupported platforms have no persistent session.
    }
  }

  String _key(String action, String content) {
    final last = _retry[action];
    if (last != null && last.content == content) return last.key;
    final key = Rules.requestId();
    _retry[action] = (content: content, key: key);
    return key;
  }

  void _check(int generation) {
    if (generation != _generation) throw WorkshopError.auth;
  }

  Uri _object(String raw, String folder) {
    final uri = Uri.parse(raw);
    if (!uri.hasAuthority ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.origin != _origin.origin ||
        !uri.path.startsWith('$_base/$folder/')) {
      throw const FormatException();
    }
    return uri;
  }

  Never _fail(int status, Uint8List bytes) {
    if (status == 429) {
      int? delay;
      try {
        delay = jsonDecode(utf8.decode(bytes))['error']['retryAfter'] as int?;
      } on Object {
        delay = null;
      }
      if (delay != null && delay > 0) throw WorkshopThrottle(delay);
      throw WorkshopError.rateLimited;
    }
    throw switch (status) {
      400 || 413 || 415 => WorkshopError.invalid,
      401 => WorkshopError.auth,
      403 => WorkshopError.forbidden,
      404 => WorkshopError.missing,
      409 => WorkshopError.conflict,
      412 => WorkshopError.stale,
      503 => WorkshopError.unavailable,
      _ => const FormatException(),
    };
  }

  Future<_Json> _call(
    String method,
    String path, {
    _Json? body,
    Map<String, String>? query,
    bool auth = false,
    int expected = 200,
    int? match,
  }) async {
    final generation = _generation;
    final action = path == '/auth/sms'
        ? 'sms:${body!['phone']}'
        : '$method $path';
    final until = _cooldowns[action];
    if (until != null) {
      final ms = until.difference(DateTime.now()).inMilliseconds;
      if (ms > 0) throw WorkshopThrottle((ms + 999) ~/ 1000);
      _cooldowns.remove(action);
    }
    final uri = _origin.resolve('$_base$path').replace(queryParameters: query);
    for (var attempt = 0; ; attempt++) {
      _check(generation);
      final session = _session;
      if (auth && session == null) throw WorkshopError.auth;
      final payload = path == '/auth/logout'
          ? {'refreshToken': session!.refresh}
          : body;
      final (status, bytes) = await _transfer(
        method,
        uri,
        {
          'X-Workshop-Code-Types': 'shareCode,gamertag',
          if (auth) 'Authorization': 'Bearer ${session!.access}',
          if (payload != null)
            'Content-Type': 'application/json; charset=utf-8',
          if (match != null) 'If-Match': '"$match"',
        },
        payload == null ? null : utf8.encode(jsonEncode(payload)),
        1024 * 1024,
      );
      _check(generation);
      if (auth && status == 401) {
        if (attempt == 0) {
          if (identical(session, _session)) await refresh();
          continue;
        }
        if (identical(session, _session)) await _clear();
      }
      if (status != expected) {
        try {
          _fail(status, bytes);
        } on WorkshopThrottle catch (e) {
          _cooldowns[action] = DateTime.now().add(Duration(seconds: e.seconds));
          rethrow;
        }
      }
      return expected == 204 ? {} : jsonDecode(utf8.decode(bytes)) as _Json;
    }
  }

  @override
  Future<bool> available() async {
    await _restoring;
    carrierEnabled = false;
    final data = await _call('GET', '/status');
    final open = data['available'] as bool;
    carrierEnabled =
        _origin.scheme == 'https' &&
        open &&
        data['oneClick'] == true;
    return open;
  }

  bool carrierEnabled = false;

  Future<void> loginWithCarrier(String token) async {
    if (!carrierEnabled || token.trim().isEmpty) {
      throw WorkshopError.unavailable;
    }
    final generation = _generation;
    final data = await _call(
      'POST',
      '/auth/one-click',
      body: {'accessToken': token, 'requestId': _key('carrier', token)},
    );
    await _acceptLogin(generation, data);
  }

  @override
  Future<void> send(String phone) async {
    if (!Rules.phone.hasMatch(phone)) throw WorkshopError.invalid;
    if (_phone == phone && _resend != null) {
      final remaining = _resend!.difference(DateTime.now()).inMilliseconds;
      if (remaining > 0) throw WorkshopThrottle((remaining + 999) ~/ 1000);
    }
    final data = await _call(
      'POST',
      '/auth/sms',
      expected: 202,
      body: {'phone': phone, 'requestId': _key('send', phone)},
    );
    _challenge = data['challengeId'] as String;
    _phone = phone;
    _resend = DateTime.now().add(Duration(seconds: data['retryAfter'] as int));
    _retry.remove('send');
  }

  _Session _readSession(_Json data) {
    final session = (
      access: data['accessToken'] as String,
      refresh: data['refreshToken'] as String,
      author: data['author'] as String,
    );
    if (session.access.isEmpty ||
        session.refresh.isEmpty ||
        session.author.isEmpty ||
        !DateTime.parse(data['expiresAt']).isAfter(DateTime.now()) ||
        !DateTime.parse(data['refreshExpiresAt']).isAfter(DateTime.now())) {
      throw const FormatException();
    }
    return session;
  }

  @override
  Future<void> login(String phone, String otp) async {
    if (_phone != phone || _challenge == null) throw WorkshopError.invalid;
    final generation = _generation;
    final data = await _call(
      'POST',
      '/auth/login',
      body: {
        'phone': phone,
        'otp': otp,
        'challengeId': _challenge,
        'requestId': _key('login', '$_challenge:$otp'),
      },
    );
    await _acceptLogin(generation, data);
  }

  Future<void> _acceptLogin(int generation, _Json data) async {
    _check(generation);
    final session = _readSession(data);
    _reset();
    await _setSession(session);
  }

  @override
  Future<void> refresh() {
    final generation = _generation;
    return _rotation ??= _rotate(generation).whenComplete(() {
      if (generation == _generation) _rotation = null;
    });
  }

  Future<void> _rotate(int generation) async {
    try {
      final old = _session;
      if (old == null) throw WorkshopError.auth;
      final data = await _call(
        'POST',
        '/auth/refresh',
        body: {'refreshToken': old.refresh, 'requestId': _refreshRequest!},
      );
      _check(generation);
      final next = _readSession(data);
      if (next.author != old.author) throw WorkshopError.auth;
      await _setSession(next);
    } catch (_) {
      if (generation == _generation) await _clear();
      throw WorkshopError.auth;
    }
  }

  @override
  Future<void> logout() async {
    final generation = _generation;
    try {
      if (_rotation != null) await _rotation;
      _check(generation);
      await _call('POST', '/auth/logout', auth: true, expected: 204);
    } finally {
      if (generation == _generation) await _clear();
    }
  }

  @override
  Future<void> cancelAccount() async {
    try {
      await _call('DELETE', '/me', auth: true, expected: 204);
      await _clear();
    } on WorkshopError catch (e) {
      if (e == WorkshopError.forbidden) {
        await _clear();
        throw WorkshopError.auth;
      }
      rethrow;
    }
  }

  Future<Uint8List> _image(Uri uri, int generation) async {
    _check(generation);
    final (status, bytes) = await _transfer(
      'GET',
      uri,
      {},
      null,
      Rules.maxBytes,
    );
    _check(generation);
    if (status != 200) _fail(status, bytes);
    return bytes;
  }

  Work _work(_Json data, {required bool mine}) {
    final generation = _generation;
    final code = data['code'] as String;
    final type = CodeType.values.byName(data['codeType'] as String? ?? 'shareCode');
    if (type.normalize(code) != code) throw const FormatException();
    final images = <Preview>[];
    for (final image in data['images'] as List) {
      final uri = _object(image['url'], 'images');
      images.add(
        Preview.remote(
          image['id'],
          uri,
          load: () => _image(uri, generation),
          thumbnail: image['thumbUrl'] == null
              ? null
              : () => _image(_object(image['thumbUrl'], 'images'), generation),
          hd: image['hdUrl'] == null
              ? null
              : () => _image(_object(image['hdUrl'], 'images'), generation),
        ),
      );
    }
    final draft = Draft(
      game: HorizonGame.values.byName(data['game']),
      kind: Kind.values.byName(data['kind']),
      ordinal: data['ordinal'],
      name: data['name'],
      code: code,
      codeType: type,
      authorized: false,
      description: data['description'],
      tuneType: data['kind'] == 'tune'
          ? TuneType.parse(data['tuneType'])
          : null,
      performance: data['performance'],
      pi: data['pi'],
      gamertag: data['gamertag'],
      images: images,
    );
    final w = Work(
      data['id'],
      draft,
      data['author'],
      Review.values.byName(data['state']),
      data['revision'],
      recommended: data['recommended'] == true,
      authorProfile: data['authorProfile'] == null
          ? null
          : _publicAuthor(data['authorProfile'] as _Json),
      reason: mine ? data['reason'] : null,
      publishedAt: data['publishedAt'] == null
          ? null
          : DateTime.parse(data['publishedAt']),
    );
    if (mine
        ? w.author != author
        : !w.visible || w.publishedAt!.isAfter(DateTime.now())) {
      throw WorkshopError.missing;
    }
    return w;
  }

  PublicAuthor _publicAuthor(_Json data) {
    final name = data['displayName'] as String;
    if (!Rules.validDisplayName(name) || name != name.trim()) {
      throw const FormatException('Invalid display name');
    }
    final badges = (data['badges'] as List).toSet();
    return (
      displayName: name,
      badges: {
        for (final badge in AuthorBadge.values)
          if (badges.contains(badge.name)) badge,
      },
    );
  }

  AuthorProfile _profile(_Json data) {
    final pending = data['nameRequest'] as _Json?;
    return (
      public: _publicAuthor(data),
      nameRequest: pending == null
          ? null
          : (
              displayName: pending['displayName'] as String,
              state: NameReview.values.byName(pending['state'] as String),
            ),
    );
  }

  @override
  Future<AuthorProfile> profile() async {
    final profile = _profile(await _call('GET', '/me/profile', auth: true));
    final request = profile.nameRequest;
    if (request != null &&
        request.state != NameReview.pending &&
        _retry['display-name']?.content == request.displayName) {
      _retry.remove('display-name');
    }
    return profile;
  }

  @override
  Future<AuthorProfile> requestDisplayName(String name) async {
    final value = name.trim();
    if (!Rules.validDisplayName(value)) throw WorkshopError.invalid;
    return _profile(
      await _call(
        'POST',
        '/me/profile/name-requests',
        auth: true,
        expected: 201,
        body: {'displayName': value, 'requestId': _key('display-name', value)},
      ),
    );
  }

  @override
  Future<WorkPage> list(WorkQuery query, {String? cursor}) async {
    final data = await _call(
      'GET',
      query.mine ? '/me/works' : '/works',
      auth: query.mine,
      query: {
        'cursor': ?cursor,
        if (!query.mine) ...{
          'limit': query.limit.toString(),
          'game': query.game!.name,
          'kind': query.kind!.name,
          if (query.brand != null) 'brand': query.brand!,
          if (query.ordinal != null) 'ordinal': query.ordinal.toString(),
          if (query.kind == Kind.tune && query.tuneType != null)
            'tuneType': query.tuneType!.name,
          if (query.performance != null) 'performance': query.performance!,
          if (query.search.trim().isNotEmpty) 'search': query.search.trim(),
        },
      },
    );
    final items = <Work>[];
    for (final item in data['items'] as List) {
      if (!query.mine &&
          (item['state'] != 'approved' || item['publishedAt'] == null)) {
        continue;
      }
      final work = _work(item, mine: query.mine);
      if (query.tuneType == null || query.tuneType == work.draft.tuneType) {
        items.add(work);
      }
    }
    return (items: items, next: data['next'] as String?);
  }

  String _id(String id) => Uri.encodeComponent(id);
  @override
  Future<Work> detail(String id) async =>
      _work(await _call('GET', '/works/${_id(id)}'), mine: false);
  @override
  Future<Work> ownDetail(String id) async =>
      _work(await _call('GET', '/me/works/${_id(id)}', auth: true), mine: true);

  Future<String> _upload(Preview photo, int generation) async {
    _check(generation);
    if (photo.id != null) return photo.id!;
    final files = photo.variants!;
    var upload = _uploads[photo] ??= _Upload();
    if (upload.done) return upload.id!;
    if (upload.expires?.isBefore(DateTime.now()) == true) {
      upload = _uploads[photo] = _Upload();
    }
    if (upload.urls == null) {
      final result = await _call(
        'POST',
        '/uploads',
        auth: true,
        expected: 201,
        body: {
          'mime': 'image/webp',
          'sizes': {
            for (final entry in files.entries)
              entry.key.name: entry.value.length,
          },
          'requestId': upload.request,
        },
      );
      upload.id = result['imageId'] as String;
      upload.expires = DateTime.parse(result['expiresAt']);
      upload.urls = {
        for (final size in PhotoSize.values)
          size: _object(result['putUrls'][size.name], 'objects'),
      };
      if (upload.urls!.values.toSet().length != PhotoSize.values.length) {
        _uploads[photo] = null;
        throw const FormatException();
      }
    }
    for (final size in PhotoSize.values) {
      if (upload.sent.contains(size)) continue;
      _check(generation);
      final (status, response) = await _transfer(
        'PUT',
        upload.urls![size]!,
        {'Content-Type': 'image/webp'},
        files[size]!,
        65536,
      );
      _check(generation);
      if (status == 403 || status == 404) {
        _uploads[photo] = null;
        throw WorkshopError.invalid;
      }
      if (status != 204) _fail(status, response);
      upload.sent.add(size);
    }
    upload.done = true;
    return upload.id!;
  }

  @override
  Future<Work> save(Draft draft, String requestId, {Work? previous}) async {
    if (!draft.valid) throw WorkshopError.invalid;
    final generation = _generation;
    if (!signedIn) throw WorkshopError.auth;
    if (draft.codeType == CodeType.gamertag) {
      final status = await _call('GET', '/status');
      _check(generation);
      if (status['available'] != true) throw WorkshopError.unavailable;
      if (status['gamertagLookup'] != true) throw WorkshopError.gameIdUnavailable;
    }
    final ids = [
      for (final photo in draft.images) await _upload(photo, generation),
    ];
    _check(generation);
    final data = await _call(
      previous == null ? 'POST' : 'PUT',
      previous == null ? '/works' : '/me/works/${_id(previous.id)}',
      auth: true,
      expected: previous == null ? 201 : 200,
      body: {
        ...draft.fields(ids),
        'requestId': requestId,
        if (previous != null) 'revision': previous.revision,
      },
    );
    final saved = _work(data, mine: true);
    if (saved.state != Review.pending) throw WorkshopError.conflict;
    return saved;
  }

  @override
  Future<void> withdraw(Work work) async {
    await _call(
      'POST',
      '/me/works/${_id(work.id)}/withdraw',
      auth: true,
      body: {
        'revision': work.revision,
        'requestId': _key('withdraw:${work.id}', work.revision.toString()),
      },
    );
    _retry.remove('withdraw:${work.id}');
  }

  @override
  Future<void> delete(Work work) async {
    await _call(
      'DELETE',
      '/me/works/${_id(work.id)}',
      auth: true,
      match: work.revision,
      expected: 204,
    );
  }

  @override
  Future<void> report(String id, Reason reason, String requestId) async {
    final result = await _call(
      'POST',
      '/works/${_id(id)}/reports',
      expected: 202,
      body: {'reason': reason.name, 'requestId': requestId},
    );
    if (result['id'] != requestId) throw const FormatException();
  }
}

class _Upload {
  final request = Rules.requestId();
  String? id;
  Map<PhotoSize, Uri>? urls;
  final sent = <PhotoSize>{};
  DateTime? expires;
  bool done = false;
}
