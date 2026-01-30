import 'package:flutter/material.dart';

class MyColors {
  static const Color primaryColor = Color(0xFF0a3b55);
  static const Color secondaryColor = Color(0xFF269CB0);
  static const Color accentColor = Color(0xFF7dc142);
  static Color waitingColor = Colors.orange.shade600;
  static const Color backgroundColor = Color(0xFFF5F5F5);
  static const Color textColor = Color(0xFF333333);
  static const Color greyColor = Color(0xFF888888);
  static const LinearGradient gradientOne = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.6, 1.0],
    colors: [
      Color(0xFF269CB0),
      Color.fromARGB(255, 21, 81, 114),
      Color(0xFF0a3b55),
    ],
  );
  static const LinearGradient gradientTwo = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomCenter,
    stops: [0.0, 0.5, 1.0],
    colors: [
      Color.fromARGB(255, 46, 208, 173),
      Color.fromARGB(255, 66, 193, 153),
      Color(0xFF7dc142),
    ],
  );
  static BoxShadow boxShadow = BoxShadow(
    color: accentColor.withOpacity(0.4),
    blurRadius: 15,
    spreadRadius: 5,
    offset: const Offset(0, 0),
  );
}
