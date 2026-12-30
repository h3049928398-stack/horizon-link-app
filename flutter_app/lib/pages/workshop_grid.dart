part of 'workshop_page.dart';

class _WorkshopTile extends StatelessWidget {
  const _WorkshopTile(this.work, this.open);
  final Work work;
  final ValueChanged<Work> open;

  @override
  Widget build(BuildContext context) {
    final draft = work.draft;
    final type = Theme.of(context).textTheme;
    final title = type.titleMedium!.copyWith(
      fontWeight: FontWeight.w700,
      height: 1.3,
    );
    final meta = type.bodySmall!.copyWith(color: context.appMuted, height: 1.4);
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle style) =>
        (scaler.scale(style.fontSize!) * style.height!).ceilToDouble();

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorkshopCover(work),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: SizedBox(
            height: line(title) * 2,
            child: Text(
              draft.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: title,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: SizedBox(
            height: line(meta),
            child: DefaultTextStyle.merge(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: _CarText(draft.game, draft.ordinal, style: meta),
            ),
          ),
        ),
        Container(
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(
            start: 12,
            end: kMinInteractiveDimension,
          ),
          constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
          child: Text(
            work.displayAuthor,
            semanticsLabel: '${context.tr('工坊作者')} ${work.displayAuthor}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: meta.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );

    return AppGroup(
      children: [
        Stack(
          children: [
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => open(work),
                child: summary,
              ),
            ),
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: _Code(draft, compact: true),
            ),
          ],
        ),
      ],
    );
  }
}

class _WorkshopCover extends StatelessWidget {
  const _WorkshopCover(this.work);
  final Work work;

  @override
  Widget build(BuildContext context) {
    final draft = work.draft;
    final performance = draft.performance != null || draft.pi != null;
    final featured = work.recommended && work.state == Review.approved;
    final badges = work.authorProfile?.badges ?? const <AuthorBadge>{};
    final marked = performance || featured || badges.isNotEmpty;
    return Stack(
      children: [
        if (draft.images.isNotEmpty)
          _Photo(draft.images.first, small: true, fit: BoxFit.cover)
        else
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, marked ? 28 : 10, 20, 10),
                child: Center(child: _emblem(context, draft)),
              ),
            ),
          ),
        if (marked)
          PositionedDirectional(
            top: 6,
            start: 6,
            end: 6,
            height: 20,
            child: Row(
              spacing: 2,
              children: [
                Expanded(
                  child: performance
                      ? FittedBox(
                          alignment: AlignmentDirectional.centerStart,
                          fit: BoxFit.scaleDown,
                          child: _PerformanceBadge(draft),
                        )
                      : const SizedBox.shrink(),
                ),
                for (final badge in AuthorBadge.values)
                  if (badges.contains(badge))
                    Image.asset(
                      'assets/workshop_${badge.name}.png',
                      width: 18,
                      height: 18,
                      cacheWidth: 76,
                      semanticLabel: context.tr(badge.label),
                      errorBuilder: (_, _, _) => Icon(
                        Icons.person_rounded,
                        size: 18,
                        semanticLabel: context.tr(badge.label),
                      ),
                    ),
                if (featured)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.appSurface,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.star_rounded,
                      size: 20,
                      color: context.appAccentText,
                      semanticLabel: context.tr('作品推荐'),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _emblem(BuildContext context, Draft draft) {
    final fallback = Icon(
      draft.kind == Kind.tune ? Icons.tune_rounded : Icons.palette_outlined,
      color: context.appMuted,
    );
    return FutureBuilder<CarCatalog>(
      key: ValueKey(draft.game),
      future: CarCatalog.load(draft.game),
      builder: (context, cars) {
        final code = cars.data?[draft.ordinal]?.brandIcon;
        if (code == null) return fallback;
        return FutureBuilder<BrandEmblemCatalog>(
          future: BrandEmblemCatalog.load(),
          builder: (context, logos) {
            final art = logos.data?[code];
            if (art == null) return fallback;
            return ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 84, maxHeight: 44),
              child: AspectRatio(
                aspectRatio: art.aspect,
                child: BrandEmblem(code: code, data: art, dark: context.isDark),
              ),
            );
          },
        );
      },
    );
  }
}
