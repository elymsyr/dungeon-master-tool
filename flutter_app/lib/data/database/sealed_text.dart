import 'package:drift/drift.dart';

import '../../application/services/media_seal.dart';

/// Katılınan dünyadan gelen içerik satırda mühürlü durur. Okuma her yerde
/// kendiliğinden açar; mühürlemeyi DAO yapar (yalnız o dünyanın satırları).
class SealedText extends TypeConverter<String, String> {
  const SealedText();

  @override
  String fromSql(String fromDb) => MediaSeal.openText(fromDb);

  @override
  String toSql(String value) => value;
}
