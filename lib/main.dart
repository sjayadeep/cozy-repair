import 'package:flutter/material.dart';
import 'screens/repair_screen.dart';

void main() {
  runApp(const CozyRepairApp());
}

class CozyRepairApp extends StatelessWidget {
  const CozyRepairApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cozy Repair',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF10B981),
      ),
      home: const RepairScreen(),
    );
  }
}
