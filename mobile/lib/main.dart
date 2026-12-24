// ignore: deprecated_member_use
import 'package:flutter/material.dart';

void main() {
  runApp(const EnglishLearnMobileApp());
}

class EnglishLearnMobileApp extends StatelessWidget {
  const EnglishLearnMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'English Learn',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E5B8A)),
        useMaterial3: true,
      ),
      home: const Scaffold(
        body: Center(child: Text('English Learn')),
      ),
    );
  }
}
