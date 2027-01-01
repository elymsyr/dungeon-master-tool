// Concept screens share this content, so the four designs can be compared.
// Monster numbers and texts come from the app's own SRD pack.
import 'dart:io';

import 'package:dungeon_master_tool/domain/entities/schema/builtin/srd_core/creature_actions.dart';
import 'package:dungeon_master_tool/domain/entities/schema/builtin/srd_core/monsters.dart';
import 'package:flutter/material.dart';

const assetDir = 'test/ui_concepts/assets';
ImageProvider art(String name) => FileImage(File('$assetDir/$name'));

const images = [
  'aboleth.webp', 'logo.png', 'Aegis-Banner.webp', 'Elymsyr-Panorama.webp',
  'Votumar-Panorama.webp', 'Lucid-Triton-Panorama.webp', 'Gelgit-Gecesi.webp',
  'Kaptan-Caelynn.webp', 'Merla-Tealeaf.webp', 'Alton-Leagallow.webp',
  'Halim.webp', 'Milo-Goodbarrel.webp',
];

final _boss = srdMonsters().firstWhere((m) => m['name'] == 'Aboleth');
final Map<String, dynamic> bossFields =
    (_boss['attributes'] as Map).cast<String, dynamic>();
final String bossText = _boss['description'] as String;
final Map<String, int> abilities =
    (bossFields['stat_block'] as Map).cast<String, int>();

String actionText(String name) =>
    (srdCreatureActions().firstWhere((a) => a['name'] == name)['description']
            as String)
        .replaceAll('*', '');

String mod(int v) {
  final m = ((v - 10) / 2).floor();
  return m >= 0 ? '+$m' : '$m';
}

class World {
  const World(this.name, this.info, this.cover, {this.online = false});
  final String name, info, cover;
  final bool online;
}

const worlds = [
  World('Aegis: Meridia', 'D&D 5e, played yesterday', 'Aegis-Banner.webp', online: true),
  World('The Drowned Harbor', 'D&D 5e, 3 days ago', 'Gelgit-Gecesi.webp'),
  World('Votumar Keep', 'D&D 5e, last week', 'Votumar-Panorama.webp'),
];

class Fighter {
  const Fighter(this.name, this.init, this.hp, this.max, this.ac, this.img,
      {this.condition, this.enemy = false});
  final String name, img;
  final int init, hp, max, ac;
  final String? condition;
  final bool enemy;
}

const fighters = [
  Fighter('Alton', 19, 24, 38, 15, 'Alton-Leagallow.webp', condition: 'Charmed'),
  Fighter('Aboleth', 14, 112, 150, 17, 'aboleth.webp', enemy: true),
  Fighter('Merla', 12, 31, 31, 14, 'Merla-Tealeaf.webp'),
  Fighter('Halim', 8, 9, 27, 13, 'Halim.webp', condition: 'Prone'),
];
