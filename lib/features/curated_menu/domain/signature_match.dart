import '../../plate_builder/domain/plate_selection.dart';
import '../data/signature_plate_catalog.dart';
import 'signature_plate.dart';

/// The chef's plate [selection] is, if its three components are exactly one.
///
/// Matched on components rather than on how the guest got there: a plate built
/// by hand that happens to equal a signature *is* that signature to the kitchen.
SignaturePlate? signaturePlateFor(PlateSelection selection) {
  for (final SignaturePlate plate in SignaturePlateCatalog.all) {
    if (plate.protein == selection.protein &&
        plate.carb == selection.carb &&
        plate.fiber == selection.fiber) {
      return plate;
    }
  }
  return null;
}
