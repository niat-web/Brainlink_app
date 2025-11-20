import 'sms_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationService {
  final SmsService _smsService = SmsService();

  Future<String> _getParentMobile() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("parent_mobile") ?? "0000000000";
  }

  // instructor has fixed number
  final String instructorMobile = "918978854481";

  Future<void> sendStatusToParentAndInstructor({
    required String status,
    required String message,
  }) async {
    final parentMobile = await _getParentMobile();

    final smsMessage =
        "Alert: $status\n$message\n- BrainLink Monitoring System";

    print("📩 SENDING SMS TO PARENT → $parentMobile");
    _smsService.sendSms(mobile: parentMobile, message: smsMessage);

    print("📩 SENDING SMS TO INSTRUCTOR → $instructorMobile");
    _smsService.sendSms(mobile: instructorMobile, message: smsMessage);
  }
}
