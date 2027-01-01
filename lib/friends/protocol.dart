import 'dart:convert';

import 'package:flutter/widgets.dart';

/// Phones can only play together when they speak the same version. Raise it
/// with every change to the messages or to the rules of the game.
const protocolVersion = 5;

/// Both sides call out this often, and hang up after this many silences.
const heartbeat = Duration(seconds: 4);
const maxSilence = 4;

/// Why a guest is no longer at a table.
enum Goodbye {
  closed('The table was closed'),
  removed('The host gave your seat to someone else'),
  full('This table is full'),
  version(
    'Your phones have different versions of the game. '
    'Install the newest one on both',
  ),
  unreachable('The connection was lost');

  const Goodbye(this.label);
  final String label;
}

String encode(String type, [Map<String, Object?> more = const {}]) =>
    jsonEncode({'t': type, ...more});

/// Reads a message, or returns null if it is not one.
Map<String, dynamic>? decode(String text) {
  try {
    final json = jsonDecode(text);
    return json is Map<String, dynamic> && json['t'] is String ? json : null;
  } on FormatException {
    return null;
  }
}

/// Spaces, line breaks, and signs that are invisible or turn text around.
/// The one that joins emoji (U+200D) may stay.
final _blank = RegExp(
  r'[\p{Cc}\p{Z}\s\u200B\u200C\u200E\u200F\u202A-\u202E\u2060-\u2069\uFEFF]+',
  unicode: true,
);

/// A name as it may appear on somebody else's screen: one short line.
String cleanName(Object? name, {String otherwise = 'Friend'}) {
  if (name is! String) return otherwise;
  final line = name
      .replaceAll(_blank, ' ')
      .trim()
      .characters
      .take(12)
      .string
      .trim();
  return line.isEmpty ? otherwise : line;
}
