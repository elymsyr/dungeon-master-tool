import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;

import '../../core/config/app_paths.dart';

/// Katılınan dünyadan inen medya diskte mühürlü durur: dosyayı uygulama
/// dışında açan biri görseli göremez. Anahtar işletim sisteminin anahtar
/// kasasında; uygulamayı kurcalayabilen birine karşı koruma değildir.
///
/// Dosya: `DMTSEAL1` + anahtar kimliği (4) + nonce (12) + şifreli veri +
/// MAC (16), ChaCha20-Poly1305. Dosya adı yine düz baytların sha'sı.
class MediaSeal {
  MediaSeal(Uint8List key, {this.durable = true})
      : _key = key,
        _keyId = Uint8List.fromList(
            hash.sha256.convert(key).bytes.sublist(0, 4));

  final Uint8List _key;
  final Uint8List _keyId;

  /// Anahtar kalıcı yerinden mi geldi? Anahtar kasası o an okunamadığı için
  /// yeni üretildiyse false: o durumda açılamayan veri **silinmez**, kasa
  /// sonraki açılışta geri gelebilir.
  final bool durable;

  static const _magic = [0x44, 0x4d, 0x54, 0x53, 0x45, 0x41, 0x4c, 0x31];
  static const _nonceLength = 12;
  static const _macLength = 16;
  static const _headerLength = 8 + 4;
  static const _storageName = 'dmt.media_key';

  static Future<MediaSeal>? _instance;

  /// Cihazın mührü; anahtar ilk istekte okunur, yoksa üretilir.
  static Future<MediaSeal> instance() =>
      _instance ??= _load().then((seal) => _loaded = seal);

  /// Yüklenmişse mühür. Veritabanı satırları senkron açıldığı için, katılınan
  /// dünyası olan veritabanı açılırken [instance] beklenir.
  static MediaSeal? _loaded;

  @visibleForTesting
  static set testInstance(MediaSeal? seal) {
    _loaded = seal;
    _instance = seal == null ? null : Future.value(seal);
  }

  static Future<MediaSeal> _load() async {
    const storage = FlutterSecureStorage(
      iOptions: IOSOptions(
          accessibility: KeychainAccessibility.first_unlock_this_device),
      // Data-protection keychain imzasız/entitlement'sız macOS yapısında yok.
      mOptions: MacOsOptions(usesDataProtectionKeychain: false),
    );
    try {
      final stored = await storage.read(key: _storageName);
      if (stored != null) return MediaSeal(_fromHex(stored));
      final key = _newKey();
      await storage.write(key: _storageName, value: _toHex(key));
      return MediaSeal(key);
    } catch (e) {
      // Anahtar kasası yok (keyring'siz Linux): anahtar dosyada durur.
      debugPrint('MediaSeal: anahtar kasası kullanılamıyor: $e');
      final file = File(p.join(AppPaths.dataRoot, '.media_key'));
      if (await file.exists()) {
        return MediaSeal(_fromHex((await file.readAsString()).trim()));
      }
      final key = _newKey();
      await file.writeAsString(_toHex(key), flush: true);
      return MediaSeal(key, durable: false);
    }
  }

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
        List.generate(length, (_) => random.nextInt(256)));
  }

  static Uint8List _newKey() => _randomBytes(32);

  static String _toHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static Uint8List _fromHex(String hex) => Uint8List.fromList([
        for (var i = 0; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ]);

  static bool isSealedBytes(List<int> bytes) {
    if (bytes.length < _magic.length) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  static Future<Uint8List> _header(File file) async {
    final reader = await file.open();
    try {
      return await reader.read(_headerLength);
    } finally {
      await reader.close();
    }
  }

  static Future<bool> isSealed(File file) async =>
      isSealedBytes(await _header(file));

  /// [isSealed]'ın senkronu: widget'ın çözümüne bir tur daha eklemez.
  static bool isSealedSync(File file) {
    if (!file.existsSync()) return false;
    final reader = file.openSync();
    try {
      return isSealedBytes(reader.readSync(_magic.length));
    } finally {
      reader.closeSync();
    }
  }

  /// Mühürlü dosya bu cihazın anahtarıyla mı mühürlenmiş? Telefon yedeğinden
  /// dönen dosyanın anahtarı gelmez; o dosya yeniden indirilmelidir.
  static Future<bool> canOpen(File file) async {
    final header = await _header(file);
    if (!isSealedBytes(header)) return true;
    if (header.length < _headerLength) return false;
    final seal = await instance();
    return listEquals(header.sublist(_magic.length), seal._keyId);
  }

  /// Dosyanın düz baytları; mühürlü değilse olduğu gibi. Görseli bayt olarak
  /// okuyan her yer bunu kullanır.
  static Future<Uint8List> readBytes(File file) async {
    final bytes = await file.readAsBytes();
    if (!isSealedBytes(bytes)) return bytes;
    return (await instance()).open(bytes);
  }

  // ── Veritabanı metinleri ────────────────────────────────────────────────

  /// Mühürlü metnin başı; SQL'de dönüştürülmemiş satırları ayıklamak için de.
  static const textPrefix = 'dmts1:';

  /// [plain]'in mühürlü hali. Zaten mühürlüyse aynen döner.
  String sealText(String plain) {
    if (plain.startsWith(textPrefix)) return plain;
    final box = const DartChacha20.poly1305Aead().encryptSync(
      utf8.encode(plain),
      secretKey: SecretKeyData(_key),
      nonce: _randomBytes(_nonceLength),
    );
    return '$textPrefix'
        '${base64Encode([..._keyId, ...box.concatenation()])}';
  }

  /// Mühürlü değilse aynen; açılamıyorsa boş.
  static String openText(String stored) {
    if (!stored.startsWith(textPrefix)) return stored;
    final seal = _loaded;
    if (seal == null) return '';
    try {
      final bytes = base64Decode(stored.substring(textPrefix.length));
      final box = SecretBox.fromConcatenation(bytes.sublist(4),
          nonceLength: _nonceLength, macLength: _macLength);
      return utf8.decode(const DartChacha20.poly1305Aead()
          .decryptSync(box, secretKey: SecretKeyData(seal._key)));
    } catch (e) {
      debugPrint('MediaSeal: satır açılamadı: $e');
      return '';
    }
  }

  /// Satırın bu anahtarla açılamayacağı kesin mi?
  bool isForeignText(String stored) {
    if (!stored.startsWith(textPrefix)) return false;
    try {
      final head = base64Decode(
          stored.substring(textPrefix.length, textPrefix.length + 8));
      return !listEquals(head.sublist(0, 4), _keyId);
    } catch (_) {
      return true;
    }
  }

  // ── Dosyalar ────────────────────────────────────────────────────────────

  Future<Uint8List> seal(Uint8List plain) {
    final key = _key;
    final keyId = _keyId;
    return Isolate.run(() async {
      final box = await Chacha20.poly1305Aead()
          .encrypt(plain, secretKey: SecretKey(key));
      return (BytesBuilder(copy: false)
            ..add(_magic)
            ..add(keyId)
            ..add(box.concatenation()))
          .takeBytes();
    });
  }

  Future<Uint8List> open(Uint8List sealed) {
    final key = _key;
    return Isolate.run(() async {
      final box = SecretBox.fromConcatenation(
        Uint8List.sublistView(sealed, _headerLength),
        nonceLength: _nonceLength,
        macLength: _macLength,
      );
      return Uint8List.fromList(await Chacha20.poly1305Aead()
          .decrypt(box, secretKey: SecretKey(key)));
    });
  }
}
