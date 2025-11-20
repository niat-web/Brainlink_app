import 'package:flutter/material.dart';

class InstructorPage extends StatelessWidget {
  const InstructorPage({super.key});

  // Static instructor data
  static const String instructorName = 'Shaik Shahed';
  static const String instructorMobile = '918978854481';
  static const String instructorStack =
      'Flutter';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Instructor Info')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Card(
          elevation: 3,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Instructor Details',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Text('Name: $instructorName'),
                const SizedBox(height: 8),
                Text('Mobile: $instructorMobile'),
                const SizedBox(height: 8),
                Text('Expertise: $instructorStack'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
