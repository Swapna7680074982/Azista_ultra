import 'package:flutter/material.dart';

class AccessValidator {
  static bool validate({
    required BuildContext context,
    required bool isOnline,
    required bool hasDistributor,
    required bool isLeave,
    bool checkDistributor = true,
  }) {
    if (checkDistributor && !hasDistributor) {
      _show(context, "Please select a distributor to continue.");
      return false;
    }

    if (!isOnline && !isLeave) {
      _show(context, "Please turn on attendance to access this feature.");
      return false;
    }

    if (isOnline && isLeave) {
      _show(context, "Leave management is unavailable while attendance is active.");
      return false;
    }

    return true;
  }

  static bool validateTab({
    required BuildContext context,
    required bool isOnline,
    required bool hasDistributor,
    required int index,
  }) {
    if (!hasDistributor && index != 0) {
      _show(context, "Please select a distributor to continue.");
      return false;
    }

    if (!isOnline && index != 0) {
      _show(context, "Please turn on attendance to access other sections.");
      return false;
    }

    return true;
  }

  static void _show(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  static void showLeaveManagementBlockedDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        icon: Icon(
          Icons.error_outline,
          color: Colors.red.shade600,
          size: 40,
        ),
        title: const Text(
          "Leave Management Unavailable",
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: const Text(
          "Leave management is unavailable while attendance is active. Please turn off attendance first.",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text(
              "OK",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}