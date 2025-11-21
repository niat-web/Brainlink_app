import 'dart:convert';
import 'package:http/http.dart' as http;
import 'brainlink_service.dart'; // for BrainWaveData

class GeminiService {
  // ⚠️ Put your Gemini API key here (testing only)
  static const String _apiKey = 'AIzaSyBBkouBdiDEq9uDv4a91Ui-6aUc6A_O_I0';
  static const String _model = 'models/gemini-1.5-flash'; // ✅ valid model

  Future<String> analyzeBrainData({
    required BrainWaveData data,
    required String status, // "attention" | "meditation"
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/$_model:generateContent?key=$_apiKey',
    );

    final prompt = '''
You are analyzing EEG and biometric data for a student using a BrainLink headset.

Current classified state: $status

Data:
- attention: ${data.attention}
- meditation: ${data.meditation}
- heartRate: ${data.heartRate}
- hrv: ${data.hrv}
- appreciation: ${data.appreciation}
- familiarity: ${data.familiarity}
- signal: ${data.signal}
- temperature: ${data.temperature}

In 2 short sentences, explain this state to a parent and an instructor in simple language, without any JSON, just plain text.
''';

    final body = jsonEncode({
      "contents": [
        {
          "parts": [
            {"text": prompt}
          ]
        }
      ]
    });

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: body,
    );

    if (response.statusCode != 200) {
      throw Exception(
          'Gemini error: ${response.statusCode} ${response.body}');
    }

    final decoded = jsonDecode(response.body);
    final text = decoded['candidates']?[0]?['content']?['parts']?[0]?['text']
            as String? ??
        '';

    return text.isEmpty
        ? 'Current state: $status. Attention: ${data.attention}, Meditation: ${data.meditation}.'
        : text.trim();
  }
}
