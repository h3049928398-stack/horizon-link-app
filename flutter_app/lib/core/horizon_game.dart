enum HorizonGame {
  fh6('FH6', 'assets/map'),
  fh5('FH5', 'assets/map_fh5');

  const HorizonGame(this.label, this.mapDirectory);

  final String label;
  final String mapDirectory;

  static HorizonGame fromJson(Object? value) =>
      value == 'fh5' ? HorizonGame.fh5 : HorizonGame.fh6;

  String mapImage(String season) => '$mapDirectory/map_$season.jpg';
}
