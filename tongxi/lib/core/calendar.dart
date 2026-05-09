import 'package:add_2_calendar/add_2_calendar.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

/// 将场次加入系统日历。
/// 返回 true 表示系统日历 App 成功拉起（不代表用户确认保存）。
Future<bool> addSessionToCalendar(Session s) async {
  final event = Event(
    title: '共读: ${s.bookTitle}',
    description: [
      s.topic,
      if ((s.description ?? '').isNotEmpty) s.description!,
      '会议链接: ${s.externalUrl ?? ''}',
    ].where((e) => e.isNotEmpty).join('\n\n'),
    location: s.externalUrl ?? '',
    startDate: s.startAt,
    endDate: s.startAt.add(Duration(minutes: s.durationMin)),
    iosParams: const IOSParams(reminder: Duration(minutes: 15)),
    androidParams: const AndroidParams(emailInvites: []),
  );
  return Add2Calendar.addEvent2Cal(event);
}
