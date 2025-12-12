// lib/features/01_dashboard/screens/notification_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/models/notification_model.dart';
import '../../../core/services/data_service.dart';
import '../../../core/providers/auth_provider.dart';
import 'package:intl/intl.dart';
import '../../05_quiz/screens/quiz_welcome_screen.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  late Future<List<NotificationModel>> _notifFuture;
  late DataService _dataService;

  @override
  void initState() {
    super.initState();
    _dataService = DataService(context);
    _loadNotifications();
    _markAllAsRead();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _notifFuture = _dataService.fetchNotifications();
    });
  }

  Future<void> _markAllAsRead() async {
    await _dataService.markAllRead();

    if (!mounted) return;

    // Refresh badge notif di navbar utama
    Provider.of<AuthProvider>(
      context,
      listen: false,
    ).checkUnreadNotifications();

    // Refresh list agar warna notif berubah menjadi "dibaca"
    _loadNotifications();
  }

  // =============================
  // Group Header Helper
  // =============================
  String _getGroupHeader(String createdAt) {
    final date = DateTime.tryParse(createdAt);
    if (date == null) return 'Lainnya';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final yesterday = today.subtract(const Duration(days: 1));

    if (target == today) return 'Hari ini';
    if (target == yesterday) return 'Kemarin';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Ags',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifikasi', style: TextStyle(color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        centerTitle: true,
        elevation: 1,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color.fromARGB(255, 4, 31, 184),
                Color.fromARGB(255, 77, 80, 255),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
      ),

      body: FutureBuilder<List<NotificationModel>>(
        future: _notifFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return const _EmptyNotificationView();
          }

          final notifs = snapshot.data!;

          // ============ GROUPING ============
          final Map<String, List<NotificationModel>> grouped = {};
          for (var n in notifs) {
            final h = _getGroupHeader(n.createdAt);
            grouped.putIfAbsent(h, () => []).add(n);
          }
          final headers = grouped.keys.toList();

          return ListView.builder(
            itemCount: headers.length,
            itemBuilder: (context, i) {
              final header = headers[i];
              final items = grouped[header]!;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                    child: Text(
                      header,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                  ...items.map(_buildNotifTile).toList(),
                ],
              );
            },
          );
        },
      ),
    );
  }

  // ============================
  // 1 Baris Notifikasi
  // ============================
  Widget _buildNotifTile(NotificationModel notif) {
    IconData icon;
    Color color;

    switch (notif.type) {
      case 'success':
        icon = Icons.check_circle;
        color = Colors.green;
        break;
      case 'warning':
        icon = Icons.warning_amber_rounded;
        color = Colors.orange;
        break;
      default:
        icon = Icons.info_outline;
        color = Colors.blue;
    }

    return GestureDetector(
      onTap: () {
        debugPrint('Notifikasi diklik: "${notif.title}"');
        _openQuizFromNotification(notif);
      },
      child: Container(
        color: notif.isRead ? Colors.white : Colors.blue.shade50,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withOpacity(0.1),
            child: Icon(icon, color: color),
          ),
          title: Text(
            notif.title,
            style: TextStyle(
              fontWeight: notif.isRead ? FontWeight.normal : FontWeight.bold,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              Text(notif.body),
              const SizedBox(height: 6),
              _buildTime(notif.createdAt),
            ],
          ),
          enabled: true,
        ),
      ),
    );
  }

  Widget _buildTime(String createdAt) {
    try {
      final date = DateTime.parse(createdAt).toLocal();
      return Text(
        DateFormat('HH:mm').format(date),
        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
      );
    } catch (_) {
      return const Text("-", style: TextStyle(fontSize: 12));
    }
  }

  // ============================
  // Logic buka kuis dari notif
  // ============================
  Future<void> _openQuizFromNotification(NotificationModel notif) async {
    try {
      if (!mounted) {
        debugPrint('⚠️ Context tidak valid (unmounted)');
        return;
      }

      // Tampilkan loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      try {
        int? quizIdToOpen;
        String? quizTitleToOpen;

        debugPrint('=== Opening Notification ===');
        debugPrint('Title: "${notif.title}"');
        debugPrint('Body: "${notif.body}"');
        debugPrint('Extra: ${notif.extra}');

        // **PRIORITAS 1: Gunakan quiz_id dari extra - PALING RELIABLE**
        if (notif.extra != null && notif.extra!.containsKey('quiz_id')) {
          final quizIdFromExtra = notif.extra!['quiz_id'];
          int? quizIdValue;

          if (quizIdFromExtra is int) {
            quizIdValue = quizIdFromExtra;
          } else if (quizIdFromExtra is String) {
            quizIdValue = int.tryParse(quizIdFromExtra);
          }

          if (quizIdValue != null && quizIdValue > 0) {
            debugPrint('✓ Found quiz_id in extra: $quizIdValue');
            debugPrint('→ Fetching quiz details from API...');

            // Fetch quiz details langsung dari API (tidak perlu recentQuizHistory)
            try {
              final quizDetails = await _dataService.fetchQuizDetails(
                quizIdValue,
              );
              quizIdToOpen = quizDetails.quizId;
              quizTitleToOpen = quizDetails.title;
              debugPrint(
                '✓ Successfully fetched from API: "$quizTitleToOpen" (ID: $quizIdToOpen)',
              );
            } catch (apiError) {
              debugPrint('⚠️ API fetch failed: $apiError');
              // Fallback: coba dari recentQuizHistory jika API gagal
              final dashboard = await _dataService.fetchStudentDashboard();
              for (var attempt in dashboard.recentQuizHistory) {
                if (attempt.quizId == quizIdValue) {
                  quizIdToOpen = attempt.quizId;
                  quizTitleToOpen = attempt.quizTitle;
                  debugPrint(
                    '✓ Fallback to recentQuizHistory: "$quizTitleToOpen"',
                  );
                  break;
                }
              }
            }
          }
        }

        // **PRIORITAS 2: Jika extra tidak ada, cari dari dashboard**
        if (quizIdToOpen == null) {
          debugPrint('→ Extra quiz_id not found, searching in dashboard...');
          final dashboard = await _dataService.fetchStudentDashboard();

          if (dashboard.recentQuizHistory.isEmpty) {
            Navigator.pop(context);
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Belum ada riwayat kuis yang dapat ditampilkan.'),
                backgroundColor: Colors.orange,
              ),
            );
            return;
          }

          debugPrint('Available quizzes:');
          for (var q in dashboard.recentQuizHistory) {
            debugPrint('  - "${q.quizTitle}" (ID: ${q.quizId})');
          }

          // Cari berdasarkan title match di body
          if (notif.body.isNotEmpty) {
            final bodyLower = notif.body.toLowerCase();
            for (var attempt in dashboard.recentQuizHistory) {
              final titleLower = attempt.quizTitle.toLowerCase();
              if (bodyLower.contains(titleLower) && titleLower.length > 2) {
                quizIdToOpen = attempt.quizId;
                quizTitleToOpen = attempt.quizTitle;
                debugPrint('✓ Matched by body title: "$quizTitleToOpen"');
                break;
              }
            }
          }

          // Cari berdasarkan title match di notif title
          if (quizIdToOpen == null && notif.title.isNotEmpty) {
            final notifTitleLower = notif.title.toLowerCase();
            for (var attempt in dashboard.recentQuizHistory) {
              final attemptTitleLower = attempt.quizTitle.toLowerCase();
              if (notifTitleLower.contains(attemptTitleLower) &&
                  attemptTitleLower.length > 2) {
                quizIdToOpen = attempt.quizId;
                quizTitleToOpen = attempt.quizTitle;
                debugPrint('✓ Matched by notif title: "$quizTitleToOpen"');
                break;
              }
            }
          }
        }

        // Validasi hasil
        if (quizIdToOpen == null || quizTitleToOpen == null) {
          Navigator.pop(context);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Tidak dapat menemukan quiz: "${notif.title}".\n'
                'Pastikan quiz sudah pernah dikerjakan.',
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ),
          );
          return;
        }

        if (quizIdToOpen <= 0) {
          Navigator.pop(context);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('ID kuis tidak valid.'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }

        Navigator.pop(context); // Tutup loading

        if (!mounted) return;

        debugPrint('→ Navigate to: $quizTitleToOpen (ID: $quizIdToOpen)');

        // Navigasi ke quiz
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => QuizWelcomeScreen(
                quizId: quizIdToOpen!,
                quizTitle: quizTitleToOpen!,
              ),
            ),
          );
        }
      } catch (innerError) {
        Navigator.pop(context);
        debugPrint('❌ Inner Error: $innerError');
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $innerError'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Outer Error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuka kuis: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

// ============================
// View placeholder empty
// ============================
class _EmptyNotificationView extends StatelessWidget {
  const _EmptyNotificationView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.notifications_off_outlined, size: 60, color: Colors.grey),
          SizedBox(height: 16),
          Text("Belum ada notifikasi", style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}
