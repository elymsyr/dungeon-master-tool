import 'package:flutter/painting.dart';

/// A hard black edge for white text that lies on a map or a picture.
///
/// Not a blurred [Shadow]: each of those is a blur pass of its own in every
/// frame, and a battle map with two dozen tokens had seventy of them. This
/// draws the letters four more times, which costs next to nothing.
const mapTextOutline = <Shadow>[
  Shadow(offset: Offset(-1, -1)),
  Shadow(offset: Offset(1, -1)),
  Shadow(offset: Offset(-1, 1)),
  Shadow(offset: Offset(1, 1)),
];
