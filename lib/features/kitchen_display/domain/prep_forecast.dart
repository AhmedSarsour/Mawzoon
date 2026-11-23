// The morning prep numbers (`prep_forecast()`, staff only). Pure models.

/// The morning prep numbers.
sealed class PrepForecast {
  const PrepForecast();
}

/// Not enough history to say.
final class PrepThin extends PrepForecast {
  /// Creates the answer.
  const PrepThin(this.days);

  /// Days of history found.
  final int days;
}

/// What to pull for today.
final class PrepReady extends PrepForecast {
  /// Creates the answer.
  const PrepReady(this.items);

  /// One row per ingredient.
  final List<PrepItem> items;
}

/// One ingredient's expected use.
final class PrepItem {
  /// Creates an item.
  const PrepItem({
    required this.nameAr,
    required this.nameEn,
    required this.unit,
    required this.average,
    required this.stock,
  });

  /// Arabic name.
  final String nameAr;

  /// English name.
  final String nameEn;

  /// `g` / `ml` / ...
  final String unit;

  /// Average use on this weekday, in the ingredient's minor unit.
  final int average;

  /// Stock now, same unit.
  final int stock;
}

/// Where the forecast comes from. Null when the server can't be reached: the
/// card then says nothing rather than a wrong number.
abstract interface class PrepSource {
  /// Today's forecast.
  Future<PrepForecast?> forecast();
}

/// `g`, `ml` or `pcs` for the server's unit name.
String prepUnit(String unit) => switch (unit) {
      'gram' => 'g',
      'millilitre' => 'ml',
      'piece' => 'pcs',
      _ => unit,
    };
