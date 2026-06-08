import 'package:flutter/material.dart';

/// Target service for sing-box urltest latency probes.
enum PingTarget {
  telegram(
    testUrl: 'https://api.telegram.org',
    shortLabel: 'TG',
    icon: Icons.send_rounded,
  ),
  google(
    testUrl: 'https://www.gstatic.com/generate_204',
    shortLabel: 'G',
    icon: Icons.language_rounded,
  );

  const PingTarget({
    required this.testUrl,
    required this.shortLabel,
    required this.icon,
  });

  final String testUrl;
  final String shortLabel;
  final IconData icon;

  static const PingTarget defaultTarget = PingTarget.telegram;
}
