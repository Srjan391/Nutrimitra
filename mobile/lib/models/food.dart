/// A Nepali dish or a packaged product. Nutrition values are per 100 g.
class Food {
  const Food({
    required this.kind,
    required this.id,
    required this.name,
    this.nameNe = '',
    this.brand = '',
    required this.servingG,
    required this.kcal100g,
    required this.protein100g,
    required this.carb100g,
    required this.fat100g,
    this.status = 'approved',
  });

  final String kind; // dish | product
  final int id;
  final String name;
  final String nameNe;
  final String brand;
  final double servingG;
  final double kcal100g;
  final double protein100g;
  final double carb100g;
  final double fat100g;
  final String status;

  bool get isDish => kind == 'dish';
  bool get isPending => status == 'pending';

  String get subtitle => [if (nameNe.isNotEmpty) nameNe, if (brand.isNotEmpty) brand].join(' · ');

  Nutrition forGrams(double grams) => Nutrition(
        kcal: kcal100g * grams / 100,
        proteinG: protein100g * grams / 100,
        carbG: carb100g * grams / 100,
        fatG: fat100g * grams / 100,
      );

  factory Food.fromJson(Map<String, dynamic> j) => Food(
        kind: j['kind'] as String,
        id: j['id'] as int,
        name: j['name'] as String,
        nameNe: j['name_ne'] as String? ?? '',
        brand: j['brand'] as String? ?? '',
        servingG: (j['serving_g'] as num).toDouble(),
        kcal100g: (j['kcal_100g'] as num).toDouble(),
        protein100g: (j['protein_100g'] as num).toDouble(),
        carb100g: (j['carb_100g'] as num).toDouble(),
        fat100g: (j['fat_100g'] as num).toDouble(),
        status: j['status'] as String? ?? 'approved',
      );
}

class Nutrition {
  const Nutrition({this.kcal = 0, this.proteinG = 0, this.carbG = 0, this.fatG = 0});

  final double kcal;
  final double proteinG;
  final double carbG;
  final double fatG;

  factory Nutrition.fromJson(Map<String, dynamic> j) => Nutrition(
        kcal: (j['kcal'] as num).toDouble(),
        proteinG: (j['protein_g'] as num).toDouble(),
        carbG: (j['carb_g'] as num).toDouble(),
        fatG: (j['fat_g'] as num).toDouble(),
      );
}
