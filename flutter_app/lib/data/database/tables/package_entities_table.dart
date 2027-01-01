import 'package:drift/drift.dart';

import '../sealed_text.dart';

import 'packages_table.dart';

/// Local entity rows scoped to a package. Matches former v11 shape.
class PackageEntities extends Table {
  TextColumn get id => text()();
  TextColumn get packageId => text().references(Packages, #id)();
  TextColumn get categorySlug => text()();
  TextColumn get name => text().map(const SealedText())();
  TextColumn get source => text().withDefault(const Constant('')).map(const SealedText())();
  TextColumn get description => text().withDefault(const Constant('')).map(const SealedText())();
  TextColumn get imagePath => text().withDefault(const Constant('')).map(const SealedText())();
  TextColumn get imagesJson => text().withDefault(const Constant('[]')).map(const SealedText())();
  TextColumn get tagsJson => text().withDefault(const Constant('[]')).map(const SealedText())();
  TextColumn get dmNotes => text().withDefault(const Constant('')).map(const SealedText())();
  TextColumn get pdfsJson => text().withDefault(const Constant('[]')).map(const SealedText())();
  TextColumn get locationId => text().nullable()();
  TextColumn get fieldsJson => text().withDefault(const Constant('{}')).map(const SealedText())();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
