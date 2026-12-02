import '../../../core/localization/localized_text.dart';
import '../../../core/menu/stock_status.dart';
import '../../../core/menu/recipe_book.dart';
import '../../offers/domain/offer_copy.dart' show platesCounted;
import 'inventory_ledger.dart';
import 'plate_recipe.dart';
import 'raw_ingredient.dart';

// The inventory page's counts and per-ingredient status line. Pure.

/// A tile of the summary strip.
enum StockBucket {
  /// Selling comfortably.
  good,

  /// Still selling, order more.
  low,

  /// The count stopped it.
  out,
}

/// Which tile [status] belongs to. Null: a manager's decision (taken off, not
/// released), which the count has nothing to say about.
StockBucket? bucketOf(StockStatus status) => switch (status) {
      InStock() => StockBucket.good,
      RunningLow() => StockBucket.low,
      SoldOut(reason: SoldOutReason.belowSafetyBuffer) => StockBucket.out,
      SoldOut() => null,
    };

/// The words beside a tile's big figure (the figure is not repeated).
String bucketCaption(StockBucket bucket, int n, AppLanguage language) {
  if (language != AppLanguage.arabic) {
    final String noun = n == 1 ? 'dish' : 'dishes';
    return switch (bucket) {
      StockBucket.good => '$noun well stocked',
      StockBucket.low => '$noun running low',
      StockBucket.out => '$noun sold out',
    };
  }
  final int tail = n % 100;
  String pick(String one, String two, String few, String many) => n == 1
      ? one
      : n == 2
          ? two
          : n == 0 || (tail >= 3 && tail <= 10)
              ? few
              : many;
  return switch (bucket) {
    StockBucket.good => pick(
        'صنف بكمية جيدة',
        'صنفان بكمية جيدة',
        'أصناف بكمية جيدة',
        'صنفًا بكمية جيدة',
      ),
    StockBucket.low => pick(
        'صنف قارب النفاد',
        'صنفان قاربا النفاد',
        'أصناف قاربت النفاد',
        'صنفًا قارب النفاد',
      ),
    StockBucket.out => pick(
        'صنف نفد',
        'صنفان نفدا',
        'أصناف نفدت',
        'صنفًا نفد',
      ),
  };
}

/// What [ingredient] alone still covers: standard plates of the dish that
/// draws on it hardest, judged on the ledger's rails. Null: no dish uses it.
/// There is no "full shelf" figure anywhere, so no gauge can be drawn.
/// O(recipes × lines).
StockStatus? ingredientStatus(
  InventoryLedger ledger,
  RawIngredient ingredient, {
  PortionFactors portions = const UncalibratedPortions(),
}) {
  int? fewest;
  for (final PlateRecipe recipe in MawzoonRecipes.all) {
    for (final RecipeLine line in recipe.lines) {
      if (line.ingredient != ingredient) continue;
      final int fits = ledger.onHand(ingredient).howManyFit(
            line.amount * portions.portionFactorFor(recipe.componentId),
          );
      if (fewest == null || fits < fewest) fewest = fits;
    }
  }
  if (fewest == null) return null;
  return StockStatus.from(
    portionsRemaining: fewest,
    safetyBuffer: ledger.rails.safetyBuffer,
    lowWaterMark: ledger.rails.lowWaterMark,
  );
}

/// The line under an ingredient's amount.
String ingredientStatusText(StockStatus status, AppLanguage language) {
  final bool ar = language == AppLanguage.arabic;
  final int n = status.portionsRemaining;
  if (n <= 0) return ar ? 'نفد' : 'Out';
  final String left =
      '${ar ? 'المتبقي' : 'Left'}: ${platesCounted(n, language)}';
  return switch (status) {
    InStock() => left,
    RunningLow() => '$left · ${ar ? 'قارب النفاد' : 'low'}',
    SoldOut() => '${ar ? 'أطباقه متوقفة' : 'Dishes stopped'} · $left',
  };
}
