import '../../l10n/app_localizations.dart';
import 'package:intl/intl.dart';

/// "today", "yesterday", "3 days ago", then the date.
String relativeDay(L10n l10n, DateTime when, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = DateTime(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime(when.year, when.month, when.day)).inDays;
  if (days <= 0) return l10n.timeToday;
  if (days == 1) return l10n.timeYesterday;
  if (days < 14) return l10n.timeDaysAgo('$days');
  return DateFormat.yMMMd(l10n.localeName).format(when);
}

/// Like [relativeDay], counting minutes and hours within the last day.
String relativeTime(L10n l10n, DateTime when, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final gone = n.difference(when);
  if (gone.inMinutes < 1) return l10n.timeNow;
  if (gone.inMinutes < 60) return l10n.timeMinutesAgo('${gone.inMinutes}');
  if (gone.inHours < 12) return l10n.timeHoursAgo('${gone.inHours}');
  return relativeDay(l10n, when.toLocal(), now: n);
}
