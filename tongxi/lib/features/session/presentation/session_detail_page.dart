import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tong_xi/config/theme.dart';
import 'package:tong_xi/core/douban_cover.dart';
import 'package:tong_xi/features/auth/application/auth_state_provider.dart';
import 'package:tong_xi/features/comment/application/comment_providers.dart';
import 'package:tong_xi/features/comment/data/comment_model.dart';
import 'package:tong_xi/features/comment/presentation/widgets/comment_composer.dart';
import 'package:tong_xi/features/comment/presentation/widgets/comment_list.dart';
import 'package:tong_xi/features/profile/data/profile_repository.dart';
import 'package:tong_xi/features/rating/application/rating_providers.dart';
import 'package:tong_xi/features/rating/presentation/widgets/rating_dialog.dart';
import 'package:tong_xi/features/replay/data/replay_repository.dart';
import 'package:tong_xi/features/replay/presentation/replay_viewer.dart';
import 'package:tong_xi/features/rsvp/application/rsvp_providers.dart';
import 'package:tong_xi/features/rsvp/data/rsvp_repository.dart';
import 'package:tong_xi/features/rsvp/presentation/widgets/rsvp_button.dart';
import 'package:tong_xi/features/session/application/session_providers.dart';
import 'package:tong_xi/features/session/data/session_model.dart';
import 'package:tong_xi/features/session/data/session_repository.dart';
import 'package:url_launcher/url_launcher.dart';

class SessionDetailPage extends ConsumerWidget {
  const SessionDetailPage({required this.sessionId, super.key});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(sessionByIdProvider(sessionId));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.ink),
          tooltip: '返回',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/discover');
            }
          },
        ),
        title: Text(
          '场次',
          style: GoogleFonts.fraunces(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_outlined, color: AppColors.ink),
            tooltip: '回到首页',
            onPressed: () => context.go('/discover'),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('加载失败：$e')),
        data: (s) {
          if (s == null) return const Center(child: Text('场次不存在'));
          final me = ref.watch(currentAuthUserProvider);
          final isHost = me != null && me.id == s.hostId;
          return _SessionScaffold(session: s, isHost: isHost);
        },
      ),
    );
  }
}

class _SessionScaffold extends ConsumerStatefulWidget {
  const _SessionScaffold({required this.session, required this.isHost});

  final Session session;
  final bool isHost;

  @override
  ConsumerState<_SessionScaffold> createState() => _SessionScaffoldState();
}

class _SessionScaffoldState extends ConsumerState<_SessionScaffold> {
  Comment? _replyTo;

  bool _canEnter(Session s) {
    final now = DateTime.now();
    final open = s.startAt.subtract(const Duration(minutes: 15));
    final close = s.endAt;
    return now.isAfter(open) &&
        now.isBefore(close) &&
        s.status != SessionStatus.cancelled;
  }

  Future<void> _enter(Session s) async {
    if (s.externalUrl == null) return;
    // 先记录入场（失败不阻塞跳转，比如未登录或网络抖动）
    try {
      await ref.read(rsvpRepositoryProvider).recordAttendance(s.id);
    } catch (_) {}
    final uri = Uri.parse(s.externalUrl!);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法打开会议链接')));
    }
  }

  Future<void> _cancel(Session s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('取消场次？'),
        content: const Text('已预约的听众会看到取消通知。此操作不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('再想想')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认取消')),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(sessionRepositoryProvider).cancel(s.id);
    ref.invalidate(sessionByIdProvider(s.id));
    ref.invalidate(upcomingSessionsProvider);
    if (mounted) context.pop();
  }

  String _fmtDateTime(DateTime t) {
    final local = t.toLocal();
    final y = local.year;
    final mo = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    return '$y-$mo-$d  $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return Column(
      children: [
        Expanded(child: _buildList(s, widget.isHost)),
        _ComposerBar(
          sessionId: s.id,
          replyTo: _replyTo,
          onCancelReply: () => setState(() => _replyTo = null),
          onReplyHandled: () => setState(() => _replyTo = null),
        ),
      ],
    );
  }

  Widget _buildList(Session s, bool isHost) {
    final hostAsync = ref.watch(profileByIdProvider(s.hostId));
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        if (s.bookCoverUrl != null)
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: DoubanCover(
                url: s.bookCoverUrl!,
                height: 200,
                fit: BoxFit.cover,
              ),
            ),
          ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              s.category.toUpperCase(),
              style: GoogleFonts.ibmPlexMono(
                fontSize: 10,
                letterSpacing: 2,
                color: AppColors.terracotta,
              ),
            ),
            if (s.recurrence != SessionRecurrence.none) ...[
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.terracotta,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  s.recurrence.chineseLabel,
                  style: GoogleFonts.ibmPlexMono(
                    fontSize: 9,
                    letterSpacing: 1.5,
                    color: AppColors.cream,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          s.bookTitle,
          style: GoogleFonts.fraunces(
            fontSize: 32,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
            height: 1.15,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 12),
        Container(width: 32, height: 1, color: AppColors.ink),
        const SizedBox(height: 12),
        Text(
          s.topic,
          style: GoogleFonts.newsreader(
            fontSize: 17,
            color: AppColors.ink2,
            height: 1.5,
          ),
        ),
        if (s.description != null) ...[
          const SizedBox(height: 16),
          _ExpandableText(
            text: s.description!,
            style: GoogleFonts.newsreader(
              fontSize: 14,
              color: AppColors.ink2,
              height: 1.6,
            ),
          ),
        ],
        const SizedBox(height: 24),
        _MetaRow(
          icon: Icons.schedule,
          label: _fmtDateTime(s.startAt),
          sub: '时长 ${s.durationMin} 分钟',
        ),
        _MetaRow(
          icon: Icons.person_outline,
          label: hostAsync.valueOrNull?.nickname ?? '主讲人',
          sub: '查看主讲人主页',
          onTap: () => context.push('/host/${s.hostId}'),
        ),
        const SizedBox(height: 28),
        if (s.status == SessionStatus.cancelled)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.paper2,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.rule),
            ),
            child: Text(
              '本场已取消',
              style: GoogleFonts.newsreader(
                fontSize: 14,
                color: AppColors.ink3,
              ),
            ),
          )
        else if (s.status == SessionStatus.ended) ...[
          _RatingEntry(session: s),
          const SizedBox(height: 16),
          _ReplaySection(session: s, isHost: isHost),
        ] else ...[
          if (!isHost) ...[
            RsvpButton(sessionId: s.id),
            const SizedBox(height: 12),
          ],
          _PrimaryButton(
            enabled: _canEnter(s),
            label: _canEnter(s) ? '入场' : '开场前 15 分钟可进入',
            onPressed: () => _enter(s),
          ),
        ],
        if (isHost && s.status == SessionStatus.scheduled) ...[
          const SizedBox(height: 16),
          _SecondaryButton(
            label: '编辑场次',
            onPressed: () => context.push('/publish/${s.id}'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _cancel(s),
            child: Text(
              '取消场次',
              style: GoogleFonts.newsreader(
                fontSize: 13,
                color: AppColors.terracottaDark,
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            '讨论区',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        _CommentsList(
          sessionId: s.id,
          onReply: (c) => setState(() => _replyTo = c),
        ),
      ],
    );
  }
}

class _CommentsList extends ConsumerWidget {
  const _CommentsList({required this.sessionId, required this.onReply});

  final String sessionId;
  final ValueChanged<Comment> onReply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(commentsBySessionProvider(sessionId));
    final me = ref.watch(currentAuthUserProvider);
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('评论加载失败：$e'),
      ),
      data: (list) => CommentList(
        comments: list,
        currentUserId: me?.id,
        onReply: onReply,
        onDelete: (c) async {
          await ref.read(commentRepositoryProvider).delete(c.id);
          ref.invalidate(commentsBySessionProvider(sessionId));
        },
      ),
    );
  }
}

class _ComposerBar extends ConsumerWidget {
  const _ComposerBar({
    required this.sessionId,
    required this.replyTo,
    required this.onCancelReply,
    required this.onReplyHandled,
  });

  final String sessionId;
  final Comment? replyTo;
  final VoidCallback onCancelReply;
  final VoidCallback onReplyHandled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(isSignedInProvider);
    return CommentComposer(
      replyToNickname: replyTo?.authorNickname,
      onCancelReply: onCancelReply,
      onSend: signedIn
          ? (text) async {
              await ref.read(commentRepositoryProvider).add(
                    sessionId: sessionId,
                    content: text,
                    // 单层嵌套：即便是点二级评论回复也回到一级（replyTo.parentId ?? replyTo.id）
                    parentId: replyTo?.parentId ?? replyTo?.id,
                  );
              onReplyHandled();
              ref.invalidate(commentsBySessionProvider(sessionId));
            }
          : null,
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.icon,
    required this.label,
    required this.sub,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.ink3),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.newsreader(
                      fontSize: 15,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: GoogleFonts.newsreader(
                      fontSize: 12,
                      color: AppColors.ink3,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(Icons.chevron_right, color: AppColors.ink4),
          ],
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.enabled,
    required this.label,
    required this.onPressed,
  });

  final bool enabled;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? AppColors.terracotta : AppColors.paper2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? onPressed : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.fraunces(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: enabled ? AppColors.cream : AppColors.ink3,
            ),
          ),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.paper,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.rule),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.newsreader(fontSize: 14, color: AppColors.ink),
          ),
        ),
      ),
    );
  }
}

/// 已结束场次的回放区块。有回放 → ReplayViewer；host 自己且无回放 → "上传回放"按钮；
/// 其他（访客 + 无回放）→ 隐藏。仅 status==ended 时才被上层调用，这里不再过滤。
class _ReplaySection extends ConsumerWidget {
  const _ReplaySection({required this.session, required this.isHost});

  final Session session;
  final bool isHost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(replayBySessionProvider(session.id));
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (r) {
        if (r != null) {
          return ReplayViewer(sessionId: session.id);
        }
        if (isHost) {
          return FilledButton.icon(
            icon: const Icon(Icons.upload),
            label: const Text('上传回放'),
            onPressed: () => context
                .push('/session/${session.id}/replay/upload'),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

/// 已结束场次的评分入口。仅当 status==ended + attended + 尚未评分时显示按钮；
/// 已评分则展示"你已评分：N 星"横条。未登录 / 未参加 / 加载失败一律隐藏。
class _RatingEntry extends ConsumerWidget {
  const _RatingEntry({required this.session});

  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendedAsync = ref.watch(hasAttendedProvider(session.id));
    final myRatingAsync = ref.watch(myRatingProvider(session.id));

    return attendedAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (attended) {
        if (!attended) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.paper2,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.rule),
            ),
            child: Text(
              '本场已结束',
              style: GoogleFonts.newsreader(
                fontSize: 14,
                color: AppColors.ink3,
              ),
            ),
          );
        }
        return myRatingAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, __) => const SizedBox.shrink(),
          data: (rating) {
            if (rating != null) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.star, size: 18, color: Colors.amber),
                    const SizedBox(width: 6),
                    Text('你已评分：${rating.score} 星'),
                    if (rating.comment != null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '"${rating.comment!}"',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: FilledButton.icon(
                icon: const Icon(Icons.star_outline),
                label: const Text('为本场评分'),
                onPressed: () async {
                  final ok =
                      await showRatingDialog(context, sessionId: session.id);
                  if (ok) {
                    ref.invalidate(
                      hostAggregateRatingProvider(session.hostId),
                    );
                  }
                },
              ),
            );
          },
        );
      },
    );
  }
}

/// Collapses long body text to [maxLines] with an ellipsis and a "展示更多"
/// toggle. The toggle is only rendered when the text actually overflows.
class _ExpandableText extends StatefulWidget {
  const _ExpandableText({required this.text, required this.style});

  static const int _collapsedLines = 6;

  final String text;
  final TextStyle style;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: _ExpandableText._collapsedLines,
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: widget.style,
              maxLines: _expanded ? null : _ExpandableText._collapsedLines,
              overflow:
                  _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (overflows)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                    child: Text(
                      _expanded ? '收起' : '展示更多',
                      style: GoogleFonts.ibmPlexMono(
                        fontSize: 11,
                        letterSpacing: 1.4,
                        color: AppColors.terracotta,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
