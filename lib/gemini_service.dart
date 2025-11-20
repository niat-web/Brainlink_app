import 'dart:convert';
import 'package:http/http.dart' as http;
import 'brainlink_service.dart';

class BrainAnalysisResult {
  final String status; // "attention" | "meditation" | "neutral"
  final String message; // human-readable message

  BrainAnalysisResult({required this.status, required this.message});
}

class GeminiService {
  // TODO: move key to backend or env; do NOT hard-code in real app
  static const String _apiKey = 'AIzaSyBBkouBdiDEq9uDv4a91Ui-6aUc6A_O_I0';
  static const String _model = 'gemini-1.5-pro';

  Future<BrainAnalysisResult> analyzeBrainData(BrainWaveData data) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent?key=$_apiKey',
    );

    final prompt =
        '''
You are analyzing EEG + biometric data of a student wearing a BrainLink device.
Fields:
- attention: ${data.attention}
- meditation: ${data.meditation}
- heartRate: ${data.heartRate}
- hrv: ${data.hrv}
- appreciation: ${data.appreciation}
- familiarity: ${data.familiarity}

You must classify the current state as one of:
- "attention" (if the student is focusing / engaged)
- "meditation" (if the student is calm / relaxed)
- "neutral" (if unclear / normal)

Respond ONLY in pure JSON (no extra text) using this format:
{
  "status": "attention | meditation | neutral",
  "message": "short human readable message for parent and instructor"
}
''';

    final body = jsonEncode({
      "contents": [
        {
          "parts": [
            {"text": prompt},
          ],
        },
      ],
    });

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: body,
    );

    if (response.statusCode != 200) {
      throw Exception('Gemini error: ${response.statusCode} ${response.body}');
    }

    final decoded = jsonDecode(response.body);

    final text =
        decoded['candidates']?[0]?['content']?['parts']?[0]?['text']
            as String? ??
        '';

    Map<String, dynamic> jsonResult;
    try {
      jsonResult = jsonDecode(text);
    } catch (_) {
      // fallback if model added extra text
      jsonResult = {
        "status": "neutral",
        "message": text.isEmpty ? "No analysis available" : text,
      };
    }

    final status = (jsonResult['status'] as String? ?? 'neutral').toLowerCase();
    final message = jsonResult['message'] as String? ?? 'No message';

    return BrainAnalysisResult(status: status, message: message);
  }
}
