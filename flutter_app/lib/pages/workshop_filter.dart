part of 'workshop_page.dart';

typedef _Selection = ({int? ordinal, CarCatalogEntry? brand});

String _performanceLabel(BuildContext context, String value) =>
    value == Rules.custom ? context.tr('自定义') : value;

TextStyle? _filterStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w700);

class _PerformanceMenu extends StatelessWidget {
  const _PerformanceMenu(
    this.game,
    this.value,
    this.change, {
    this.filter = false,
  });
  final HorizonGame game;
  final String? value;
  final ValueChanged<String?> change;
  final bool filter;
  @override
  Widget build(BuildContext context) {
    final label = context.tr(filter ? '筛选性能' : '请选择');
    final menu = AppMenu<String>(
      key: ValueKey(filter ? 'filter-performance' : 'edit-performance'),
      name: label,
      value: value ?? '',
      expanded: filter,
      textStyle: _filterStyle(context),
      options: [
        if (filter || value == null)
          ('', value == null ? label : context.tr('全部等级')),
        for (final grade in Rules.performanceOptions(game))
          (grade, _performanceLabel(context, grade)),
      ],
      onChanged: (v) => change(v.isEmpty ? null : v),
    );
    if (filter) return menu;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: menu,
      ),
    );
  }
}

class _Vehicle extends StatelessWidget {
  const _Vehicle(
    this.game,
    this.id,
    this.change, {
    this.filter = false,
    this.brand,
    this.typeMenu,
    this.performanceMenu,
  });
  final HorizonGame game;
  final int? id;
  final CarCatalogEntry? brand;
  final void Function(HorizonGame, int?, CarCatalogEntry?) change;
  final bool filter;
  final Widget? typeMenu, performanceMenu;
  Future<void> _pick(BuildContext context) async {
    try {
      final catalog = await CarCatalog.load(game);
      if (!context.mounted) return;
      final result = await showModalBottomSheet<_Selection>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => FractionallySizedBox(
          heightFactor: .88,
          child: _CarPicker(catalog, this),
        ),
      );
      if (result != null && context.mounted) {
        change(game, result.ordinal, result.brand);
      }
    } catch (_) {
      if (context.mounted) _message(context, '车辆目录加载失败');
    }
  }

  @override
  Widget build(BuildContext context) => AppGroup(
    children: [
      Row(
        children: [
          const SizedBox(width: 12),
          AppMenu<HorizonGame>(
            textStyle: _filterStyle(context),
            name: context.tr('游戏版本'),
            value: game,
            options: [for (final g in HorizonGame.values) (g, g.label)],
            onChanged: (g) {
              if (g != game) change(g, null, null);
            },
          ),
          Expanded(
            child: InkWell(
              onTap: () => _pick(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: id != null
                          ? _CarText(game, id!, style: _filterStyle(context))
                          : brand != null
                          ? Text(
                              brand!.brandFor(_language(context)),
                              style: _filterStyle(context),
                            )
                          : LText(
                              filter ? '筛选车辆' : '选择车辆',
                              style: _filterStyle(context),
                            ),
                    ),
                    Icon(Icons.arrow_drop_down, color: context.appMuted),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      if (performanceMenu != null && typeMenu != null) ...[
        const Divider(height: 1, indent: 12, endIndent: 12),
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: typeMenu,
              ),
            ),
            SizedBox(
              width: 1,
              height: 22,
              child: ColoredBox(color: context.appLine),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: performanceMenu,
              ),
            ),
          ],
        ),
      ],
    ],
  );
}

String _language(BuildContext context) =>
    Localizations.of<AppCopy>(context, AppCopy)?.language ?? 'zh';

class _CarPicker extends StatefulWidget {
  const _CarPicker(this.cars, this.vehicle);
  final CarCatalog cars;
  final _Vehicle vehicle;
  @override
  State<_CarPicker> createState() => _CarPickerState();
}

class _CarPickerState extends State<_CarPicker> {
  late CarCatalogEntry? selected = widget.vehicle.brand;
  late bool showBrands = widget.vehicle.filter;
  final input = TextEditingController();
  late final brands = {
    for (final e in widget.cars.entries)
      if (e.value.brand.isNotEmpty) e.value.brand: e.value,
  };
  final emblems = BrandEmblemCatalog.load();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void finish({int? id, CarCatalogEntry? brand}) =>
      Navigator.pop<_Selection>(context, (ordinal: id, brand: brand));

  @override
  Widget build(BuildContext context) {
    final lang = _language(context);
    final q = input.text.trim().toLowerCase();
    final cars = widget.cars.entries.where((e) {
      final car = e.value;
      if (selected != null && selected!.brand != car.brand) return false;
      return q.isEmpty ||
          '${_carName(context, car)}${modelSuffix(widget.vehicle.game, e.key)} ${car.name} ${car.brand} ${e.key}'
              .toLowerCase()
              .contains(q);
    }).toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: TextField(
                controller: input,
                decoration: InputDecoration(
                  labelText: context.tr('搜索车辆'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: context.tr('清空'),
                          onPressed: () => setState(input.clear),
                          icon: const Icon(Icons.close),
                        ),
                ),
                onChanged: (_) => setState(() => showBrands = false),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        setState(() => showBrands = !showBrands);
                      },
                      icon: Icon(
                        showBrands
                            ? Icons.expand_less
                            : Icons.grid_view_rounded,
                      ),
                      label: Text(
                        selected?.brandFor(lang) ?? context.tr('全部品牌'),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (selected != null)
                    IconButton(
                      tooltip: context.tr('全部品牌'),
                      onPressed: () => setState(() => selected = null),
                      icon: const Icon(Icons.close),
                    ),
                  if (widget.vehicle.filter)
                    TextButton(
                      onPressed: () => finish(),
                      child: const LText('清除筛选'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: showBrands
                  ? _grid(lang)
                  : cars.isEmpty
                  ? const Center(child: LText('没有匹配的车辆'))
                  : ListView.builder(
                      key: ValueKey((selected?.brand, q)),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: cars.length,
                      itemBuilder: (context, i) {
                        final entry = cars[i];
                        return ListTile(
                          selected: widget.vehicle.id == entry.key,
                          title: Text(
                            _carName(context, entry.value) +
                                modelSuffix(widget.vehicle.game, entry.key),
                          ),
                          onTap: () => finish(id: entry.key),
                        );
                      },
                    ),
            ),
            if (widget.vehicle.filter && selected != null && !showBrands)
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => finish(brand: selected),
                    child: const LText('查看该品牌作品'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _grid(String lang) {
    final entries = brands.values.toList()
      ..sort((a, b) => a.brand.toLowerCase().compareTo(b.brand.toLowerCase()));
    return FutureBuilder<BrandEmblemCatalog>(
      future: emblems,
      builder: (context, snapshot) => GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisExtent: 64 + MediaQuery.textScalerOf(context).scale(36),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        itemCount: entries.length,
        itemBuilder: (context, i) {
          final entry = entries[i];
          final art = snapshot.data?[entry.brandIcon];
          final current = entry.brand == selected?.brand;
          return Material(
            color: current
                ? context.appAccent.withValues(alpha: .16)
                : context.appSurface,
            shape: context.panelShape(
              13,
              side: BorderSide(
                color: current ? context.appAccent : context.appLine,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() {
                selected = entry;
                showBrands = false;
              }),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      height: 34,
                      child: Center(
                        child: art == null
                            ? Text(
                                entry.brand.characters.first,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 22,
                                ),
                              )
                            : AspectRatio(
                                aspectRatio: art.aspect,
                                child: BrandEmblem(
                                  code: entry.brandIcon!,
                                  data: art,
                                  dark: context.isDark,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      entry.brandFor(lang),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
