import 'package:shared_preferences/shared_preferences.dart';
import 'sms_service.dart';
import 'instructor_page.dart';

class NotificationService {
  final SmsService _smsService = SmsService();

  Future<String?> _getParentMobile() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("parent_mobile");
  }

  String get _instructorMobile => InstructorPage.instructorMobile;

  Future<void> sendStatusToParentAndInstructor({
    required String status, // "attention" or "meditation"
    required String message, // AI-generated explanation
  }) async {
    final parentMobile = await _getParentMobile();
    final instructorMobile = _instructorMobile;

    if ((parentMobile == null || parentMobile.isEmpty) &&
        (instructorMobile.isEmpty)) {
      print(" 📩 No mobile numbers available for SMS.");
      return;
    }

    final smsMessage =
        "Alert: $status\n$message\n- BrainLink Monitoring System";

    if (parentMobile != null && parentMobile.isNotEmpty) {
      print("📩 SENDING SMS TO PARENT → $parentMobile");
      _smsService.sendSms(mobile: parentMobile, message: smsMessage);
    }

    if (instructorMobile.isNotEmpty) {
      print("📩 SENDING SMS TO INSTRUCTOR → $instructorMobile");
      _smsService.sendSms(mobile: instructorMobile, message: smsMessage);
    }
  }
}
