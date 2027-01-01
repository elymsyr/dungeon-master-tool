import 'package:flutter/material.dart';

/// Text style in one of the concept families.
TextStyle ts(String family, double size, Color color,
        {FontWeight w = FontWeight.w400, double? h, double? ls}) =>
    TextStyle(
        fontFamily: family,
        fontSize: size,
        color: color,
        fontWeight: w,
        height: h,
        letterSpacing: ls,
        decoration: TextDecoration.none);

Widget cover(ImageProvider img, {double? w, double? h, double r = 0, Alignment a = Alignment.center}) =>
    ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: Image(image: img, width: w, height: h, fit: BoxFit.cover, alignment: a),
    );

const gap4 = SizedBox(height: 4, width: 4);
const gap8 = SizedBox(height: 8, width: 8);
const gap12 = SizedBox(height: 12, width: 12);
const gap16 = SizedBox(height: 16, width: 16);
const gap24 = SizedBox(height: 24, width: 24);
