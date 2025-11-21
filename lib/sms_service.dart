import 'package:http/http.dart' as http;

class SmsService {
  // ⚠️ Replace with your real MSG91 auth key
  final String authKey = "478801AvBz2IdY691ee354P1";
  final String senderId = "BRNAPP"; // your approved sender ID
  final String route = "4"; // transactional

  Future<void> sendSms({
    required String mobile,
    required String message,
  }) async {
    // mobile should be like 91xxxxxxxxxx
    final url =
        "https://api.msg91.com/api/sendhttp.php"
        "?mobiles=$mobile"
        "&authkey=$authKey"
        "&route=$route"
        "&sender=$senderId"
        "&message=${Uri.encodeComponent(message)}";

    try {
      final response = await http.get(Uri.parse(url));
      print("SMS Sent → ${response.body}");
    } catch (e) {
      print("SMS Error → $e");
    }
  }
}
