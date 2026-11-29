import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Hash del PIN de camarero (solo local; no se envía en claro).
String hashPinCamarero(String pin, {String salt = 'programa_caja_camarero'}) {
  final normalized = pin.trim();
  final bytes = utf8.encode('$salt::$normalized');
  return sha256.convert(bytes).toString();
}

bool verificarPinCamarero(String pin, String pinHash) {
  if (pinHash.isEmpty) return false;
  return hashPinCamarero(pin) == pinHash;
}
