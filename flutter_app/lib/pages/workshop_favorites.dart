part of 'workshop_page.dart';

class _WorkshopFavorites extends StatefulWidget {
  const _WorkshopFavorites(this.app, this.api);
  final AppController app;
  final WorkshopApi? api;

  @override
  State<_WorkshopFavorites> createState() => _WorkshopFavoritesState();
}

class _WorkshopFavoritesState extends State<_WorkshopFavorites> {
  late Future<bool> _available = widget.api!.available();

  void _refresh() {
    setState(() {
      _requests.clear();
      _available = widget.api!.available();
    });
  }

  final _requests = <String, Future<Work>>{};

  Future<void> _openWork(Work work) async {
    await _open<void>(
      context,
      _Details(widget.api!, work, false, app: widget.app),
    );
    if (!mounted) return;
    setState(() {
      _requests.remove(work.id);
    });
  }

  Widget _tile(String id) {
    final api = widget.api!;
    return FutureBuilder<Work>(
      key: ValueKey(id),
      future: _requests.putIfAbsent(id, () => _publicWork(api, id)),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final work = snapshot.data;
        if (work != null) return _WorkshopTile(work, _openWork);
        final missing = snapshot.error == WorkshopError.missing;
        return AppGroup(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 24, 12, 8),
              child: LText(_error(snapshot.error), textAlign: TextAlign.center),
            ),
            TextButton(
              onPressed: () => setState(() {
                _requests.remove(id);
                if (missing) widget.app.toggleWorkshopFavorite(id);
              }),
              child: LText(missing ? '移除收藏' : '重试'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ids = widget.app.settings.workshopFavorites.toList(growable: false);
    return Scaffold(
      appBar: AppBar(
        title: const LText('我的收藏'),
        actions: [
          if (ids.isNotEmpty && widget.api != null)
            IconButton(
              tooltip: context.tr('刷新'),
              icon: const Icon(Icons.refresh),
              onPressed: _refresh,
            ),
        ],
      ),
      body: SafeArea(
        child: ids.isEmpty
            ? const Center(child: LText('暂无收藏'))
            : widget.api == null
            ? const Center(child: LText('创意工坊暂未开放'))
            : FutureBuilder<bool>(
                future: _available,
                builder: (context, status) {
                  if (status.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (status.hasError) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LText(_error(status.error)),
                          TextButton(
                            onPressed: _refresh,
                            child: const LText('重试'),
                          ),
                        ],
                      ),
                    );
                  }
                  if (status.data != true) {
                    return const Center(child: LText('创意工坊暂未开放'));
                  }
                  return _gallery(ids);
                },
              ),
      ),
    );
  }

  Widget _gallery(List<String> ids) => ListView.separated(
    padding: const EdgeInsets.all(appGutter),
    itemCount: (ids.length + 1) ~/ 2,
    separatorBuilder: (_, _) => const SizedBox(height: 12),
    itemBuilder: (context, index) {
      final first = index * 2;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _tile(ids[first])),
          const SizedBox(width: 12),
          Expanded(
            child: first + 1 < ids.length
                ? _tile(ids[first + 1])
                : const SizedBox.shrink(),
          ),
        ],
      );
    },
  );
}
