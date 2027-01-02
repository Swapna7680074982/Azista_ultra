import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../models/tour_plan_models.dart';

class TourPlanHelpers {
  static String formatMonthLabel(String monthStr) {
    try {
      final parts = monthStr.split('-');
      final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), 1);
      return DateFormat('MMMM yyyy').format(dt);
    } catch (_) {
      return monthStr;
    }
  }

  static String formatShortDate(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr);
      return DateFormat('d MMM').format(dt);
    } catch (_) {
      return dateStr;
    }
  }

  static String formatDayHeader(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr);
      return DateFormat('EEE, d MMM').format(dt);
    } catch (_) {
      return dateStr;
    }
  }

  static String formatDayNumber(String dateStr) {
    final dt = DateTime.tryParse(dateStr);
    if (dt != null) return dt.day.toString();
    final parts = dateStr.split('-');
    if (parts.length == 3) {
      return (int.tryParse(parts[2]) ?? parts[2]).toString();
    }
    return dateStr;
  }

  static String? formatReviewedLine({
    required String status,
    String? reviewedBy,
    String? reviewerRole,
    String? reviewedAt,
  }) {
    final name = reviewedBy?.trim();
    final role = reviewerRole?.trim();
    final hasName = name != null && name.isNotEmpty;
    final hasRole = role != null && role.isNotEmpty;
    if (!hasName && !hasRole) return null;

    final normalized = status.toLowerCase();
    final verb = normalized == 'approved'
        ? 'Approved'
        : normalized == 'rejected'
            ? 'Rejected'
            : 'Reviewed';

    final actor = hasName && hasRole
        ? '$name ($role)'
        : hasName
            ? name
            : role!;

    String? datePart;
    if (reviewedAt != null && reviewedAt.trim().isNotEmpty) {
      final dt = DateTime.tryParse(reviewedAt.trim());
      if (dt != null) {
        datePart = DateFormat('d MMM').format(dt.toLocal());
      } else {
        datePart = reviewedAt.trim();
      }
    }

    return datePart != null ? '$verb by $actor • $datePart' : '$verb by $actor';
  }

  static Color statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'draft':
        return const Color(0xFF1565C0);
      case 'submitted':
        return const Color(0xFFE65100);
      case 'approved':
        return AppColors.green;
      case 'rejected':
        return AppColors.primary;
      case 'edit_requested':
        return const Color(0xFF6A1B9A);
      default:
        return Colors.grey.shade600;
    }
  }

  static String statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'draft':
        return 'DRAFT';
      case 'submitted':
        return 'SUBMITTED';
      case 'approved':
        return 'APPROVED';
      case 'rejected':
        return 'REJECTED';
      case 'edit_requested':
        return 'EDIT REQUESTED';
      case 'not_created':
        return 'NOT CREATED';
      case 'none':
      default:
        return 'NOT CREATED';
    }
  }

  static Color workTypeColor(String workType) {
    switch (workType.toLowerCase()) {
      case 'field':
        return AppColors.button;
      case 'meeting':
        return const Color(0xFF1565C0);
      case 'training':
        return const Color(0xFF00695C);
      case 'leave':
        return const Color(0xFFEF6C00);
      default:
        return Colors.grey.shade600;
    }
  }

  static IconData workTypeIcon(String workType) {
    switch (workType.toLowerCase()) {
      case 'field':
        return Icons.storefront_rounded;
      case 'meeting':
        return Icons.groups_rounded;
      case 'training':
        return Icons.school_rounded;
      case 'leave':
        return Icons.event_busy_rounded;
      default:
        return Icons.event_note_rounded;
    }
  }

  static String workTypeLabel(String workType) {
    switch (workType.toLowerCase()) {
      case 'field':
        return 'Field Work';
      case 'meeting':
        return 'Meeting';
      case 'training':
        return 'Training';
      case 'leave':
        return 'Leave';
      default:
        return workType.isEmpty
            ? 'Plan'
            : '${workType[0].toUpperCase()}${workType.substring(1)}';
    }
  }

  static Widget statusBadge(String status, {bool compact = false}) {
    final color = statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  static void showMessage(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : AppColors.green,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: isError ? 4 : 3),
      ),
    );
  }

  static Future<void> showSaveResultDialog(
    BuildContext context,
    TourPlanSaveResponse response, {
    String title = 'Save Summary',
  }) async {
    final failedResults = response.results.where((r) => !r.ok).toList();
    final warningResults = response.results.where((r) => r.ok && r.warnings.isNotEmpty).toList();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              response.saved > 0
                  ? (response.failed > 0 ? Icons.warning_amber_rounded : Icons.check_circle_rounded)
                  : Icons.error_outline_rounded,
              color: response.saved > 0
                  ? (response.failed > 0 ? Colors.orange.shade800 : AppColors.green)
                  : Colors.red.shade700,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(response.message, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _countPill('Saved: ${response.saved}', AppColors.green),
                  if (response.failed > 0) _countPill('Failed: ${response.failed}', Colors.red.shade700),
                  if (response.skipped > 0) _countPill('Skipped: ${response.skipped}', Colors.orange.shade800),
                ],
              ),
              if (failedResults.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Failed Dates',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 6),
                ...failedResults.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatDayHeader(r.date),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.red.shade900,
                            ),
                          ),
                          if (r.message != null)
                            Text(
                              r.message!,
                              style: TextStyle(fontSize: 12, color: Colors.red.shade800),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (warningResults.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Warnings',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(height: 6),
                ...warningResults.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${formatShortDate(r.date)}: ${r.warnings.join(', ')}',
                      style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.button,
              foregroundColor: Colors.white,
            ),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  static Widget _countPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
      ),
    );
  }

  static Future<String?> showTextInputDialog({
    required BuildContext context,
    required String title,
    required String label,
    required String hint,
    required String confirmText,
    int minLength = 3,
    Color confirmColor = AppColors.button,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _TextInputDialog(
        title: title,
        label: label,
        hint: hint,
        confirmText: confirmText,
        minLength: minLength,
        confirmColor: confirmColor,
      ),
    );
  }

  static Future<bool> showConfirmDialog({
    required BuildContext context,
    required String title,
    required String message,
    String confirmText = 'Confirm',
    Color confirmColor = AppColors.button,
  }) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        content: Text(message, style: const TextStyle(fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: confirmColor,
              foregroundColor: Colors.white,
            ),
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return res == true;
  }
}

class _TextInputDialog extends StatefulWidget {
  final String title;
  final String label;
  final String hint;
  final String confirmText;
  final int minLength;
  final Color confirmColor;

  const _TextInputDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.confirmText,
    required this.minLength,
    required this.confirmColor,
  });

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.length < widget.minLength) {
      setState(
        () => _errorText = 'Please enter at least ${widget.minLength} characters.',
      );
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: TextField(
          controller: _controller,
          maxLines: 3,
          minLines: 2,
          autofocus: true,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            errorText: _errorText,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onChanged: (_) {
            if (_errorText != null) {
              setState(() => _errorText = null);
            }
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.confirmColor,
            foregroundColor: Colors.white,
          ),
          child: Text(widget.confirmText),
        ),
      ],
    );
  }
}
