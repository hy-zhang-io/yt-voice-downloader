import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const YTAudioApp());
}

class YTAudioApp extends StatelessWidget {
  const YTAudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'YT Audio Downloader',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF6750A4),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
