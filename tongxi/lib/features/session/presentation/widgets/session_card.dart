import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/core/douban_cover.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/profile/data/user_model.dart';
import 'package:tong_xi/features/session/data/session_model.dart';

class SessionCard extends ConsumerWidget {
  const SessionCard({required this.session, super.key});

  final Session session;

  String _fmtDateTime(DateTime t) {
    final local = t.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '${local.month}月${local.day}日 · $h:$m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hostAsync = ref.watch(profileByIdProvider(session.hostId));
    return Material(
      color: AppColors.paper,
      child: InkWell(
        onTap: () => context.push('/session/${session.id}'),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppColors.rule, width: 0.5),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: session.bookCoverUrl != null
                    ? DoubanCover(
                        url: session.bookCoverUrl!,
                        width: 56,
                        height: 78,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 56,
                        height: 78,
                        color: AppColors.paper2,
                        child: const Icon(Icons.menu_book_outlined,
                            color: AppColors.ink4),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            session.bookTitle,
                            style: GoogleFonts.fraunces(
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              color: AppColors.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _CategoryTag(label: session.category),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      session.topic,
                      style: GoogleFonts.newsreader(
                        fontSize: 14,
                        color: AppColors.ink2,
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          _fmtDateTime(
                              session.nextOccurrence() ?? session.startAt),
                          style: GoogleFonts.ibmPlexMono(
                            fontSize: 11,
                            color: AppColors.terracotta,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${session.durationMin} 分钟',
                          style: GoogleFonts.newsreader(
                            fontSize: 12,
                            color: AppColors.ink3,
                          ),
                        ),
                        if (session.recurrence != SessionRecurrence.none) ...[
                          const SizedBox(width: 8),
                          _RecurrenceTag(
                              label: session.recurrence.chineseLabel),
                        ],
                        const Spacer(),
                        _HostHandle(profile: hostAsync.valueOrNull),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HostHandle extends StatelessWidget {
  const _HostHandle({required this.profile});
  final UserModel? profile;

  @override
  Widget build(BuildContext context) {
    final avatarUrl = profile?.avatarUrl;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipOval(
          child: SizedBox(
            width: 18,
            height: 18,
            child: avatarUrl != null
                ? Image.network(
                    avatarUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  )
                : _placeholder(),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          profile?.nickname ?? '…',
          style: GoogleFonts.newsreader(
            fontSize: 12,
            color: AppColors.ink3,
          ),
        ),
      ],
    );
  }

  Widget _placeholder() {
    return Container(
      color: AppColors.paper2,
      child: const Icon(Icons.person_outline,
          size: 12, color: AppColors.ink4),
    );
  }
}

class _CategoryTag extends StatelessWidget {
  const _CategoryTag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 18,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: AppColors.paper2,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: AppColors.rule, width: 0.5),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: GoogleFonts.newsreader(
          fontSize: 10,
          color: AppColors.ink2,
          height: 1.0,
        ),
      ),
    );
  }
}

class _RecurrenceTag extends StatelessWidget {
  const _RecurrenceTag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 18,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.terracotta,
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: GoogleFonts.ibmPlexMono(
          fontSize: 10,
          letterSpacing: 0.8,
          color: AppColors.cream,
          height: 1.0,
        ),
      ),
    );
  }
}
