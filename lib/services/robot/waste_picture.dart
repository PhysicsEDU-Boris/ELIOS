/// The kinds of waste the arm simulation can draw in the gripper (0258). It is the kind, not the
/// item's real shape: one camera picture does not give that.
enum WastePicture {
  battery({'baterai', 'battery', 'batteries', 'aki'}),
  phone({'ponsel', 'hp', 'handphone', 'smartphone', 'phone'}),
  dryLeaf({'daun', 'leaf', 'leaves'}, 'dry_leaf'),
  bananaPeel({'pisang', 'banana'}, 'banana_peel'),
  can({'kaleng', 'can', 'cans'}),
  glassBottle({}, 'glass_bottle'),
  plasticBottle({'botol', 'bottle', 'bottles'}, 'plastic_bottle'),
  cup({'gelas', 'cup', 'cups'}),
  cardboard({'kardus', 'cardboard', 'karton'}),
  paper({'kertas', 'paper', 'koran', 'newspaper', 'tisu', 'tissue'});

  const WastePicture(this._words, [this._file]);
  final Set<String> _words;
  final String? _file;

  String get asset => 'assets/illustrations/waste/${_file ?? name}.svg';

  /// Things named after another one: "tutup botol", "phone charger", "paper bag".
  static const _partsId = {'tutup', 'kabel', 'charger', 'kantong', 'casing', 'label', 'sedotan'};
  static const _partsEn = {'cap', 'lid', 'cable', 'charger', 'bag', 'case', 'label', 'straw'};

  /// The picture for an item's name from the scan, Indonesian or English; null when there is none.
  static WastePicture? of(String? item) {
    final words = (item ?? '').toLowerCase().split(RegExp('[^a-z]+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty || _partsId.contains(words.first)) return null;
    if (_partsEn.contains(words.last) && !words.contains('with')) return null;
    if (words.contains('karton') && words.contains('minuman')) return null; // a drink carton is no box
    final found = values.where((v) => words.any(v._words.contains)).firstOrNull;
    return found == plasticBottle && (words.contains('kaca') || words.contains('glass')) ? glassBottle : found;
  }
}
