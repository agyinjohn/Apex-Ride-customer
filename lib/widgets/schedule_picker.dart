import 'package:flutter/material.dart';

import 'common.dart';

/// Asks for a pickup date and time 20 minutes to 30 days ahead (the server's limits).
Future<DateTime?> pickScheduleTime(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now();
  final start = initial != null && initial.isAfter(now) ? initial : now;
  final date = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 30)), initialDate: start);
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial ?? now.add(const Duration(minutes: 30))),
  );
  if (time == null) return null;
  final when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  if (when.isBefore(now.add(const Duration(minutes: 20)))) {
    if (context.mounted) showInfo(context, 'Pick a time at least 20 minutes from now');
    return null;
  }
  return when;
}
