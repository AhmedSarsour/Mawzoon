import '../../curated_menu/domain/signature_match.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../../plate_builder/domain/plate_selection.dart';

/// The plate's title as the kitchen and the receipt read it: the chef plate's
/// Arabic name, else its three components. [selection] must be complete.
/// `place_order` stores this as `order_items.title`.
String plateTitleAr(PlateSelection selection) {
  final SignaturePlate? signature = signaturePlateFor(selection);
  return signature?.name.ar ??
      <String>[
        selection.protein!.name.ar,
        selection.carb!.name.ar,
        selection.fiber!.name.ar,
      ].join(' · ');
}
