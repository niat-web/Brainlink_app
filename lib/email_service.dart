import 'package:emailjs/emailjs.dart';
import 'package:emailjs/emailjs.dart' as EmailJS;

class EmailService {
  final String serviceId = "service_i5niqav";
  final String templateId = "template_30zivdo";
  final String publicKey = "bx9nd4jLxQJievYzx";

  Future<void> sendEmail({
    required String parentEmail,
    required String instructorEmail,
    required int attention,
    required int meditation,
  }) async {
    try {
      final now = DateTime.now().toString();

      final params = {
        "parent_email": parentEmail,
        "instructor_email": instructorEmail,
        "attention": attention.toString(),
        "meditation": meditation.toString(),
        "timestamp": now,
      };

      await EmailJS.send(
        serviceId,
        templateId,
        params,
        Options(publicKey: publicKey, privateKey: null),
      );

      print("📧 EMAIL SENT SUCCESSFULLY!");
    } catch (e) {
      print("❌ EMAIL ERROR: $e");
    }
  }
}
