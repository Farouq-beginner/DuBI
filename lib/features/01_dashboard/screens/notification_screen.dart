// lib/features/01_dashboard/screens/notification_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/models/notification_model.dart';
import '../../../core/models/student_dashboard_model.dart';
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

    return Container(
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
        onTap: () => _openQuizFromNotification(notif),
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
  // Logic buka kuis dari notif - Cari quiz sesuai urutan notifikasi
  // ============================
  Future<void> _openQuizFromNotification(NotificationModel notif) async {
    try {
      // 1. Ambil dashboard untuk cari quiz yang sudah dikerjakan
      final dashboard = await _dataService.fetchStudentDashboard();
      
      if (dashboard.recentQuizHistory.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Belum ada riwayat kuis yang dapat ditampilkan.'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
      
      RecentQuizAttempt? targetAttempt;
      
      // 2. Coba ambil quiz_id dari extra data notifikasi (jika server include)
      if (notif.extra != null && notif.extra!.containsKey('quiz_id')) {
        final quizIdFromExtra = notif.extra!['quiz_id'];
        int? quizIdValue;
        
        // Handle both int dan string dari JSON
        if (quizIdFromExtra is int) {
          quizIdValue = quizIdFromExtra;
        } else if (quizIdFromExtra is String) {
          quizIdValue = int.tryParse(quizIdFromExtra);
        }
        
        debugPrint('Found quiz_id in extra: $quizIdValue');
        
        // Cari quiz dengan ID yang match
        if (quizIdValue != null) {
          for (var attempt in dashboard.recentQuizHistory) {
            if (attempt.quizId == quizIdValue) {
              targetAttempt = attempt;
              debugPrint('Matched by quiz_id: "${attempt.quizTitle}" (ID: ${attempt.quizId})');
              break;
            }
          }
        }
      }
      
      // 3. Jika tidak ketemu via extra, gunakan urutan index
      if (targetAttempt == null) {
        final allNotifications = await _dataService.fetchNotifications();
        
        debugPrint('Total notifications: ${allNotifications.length}');
        
        // Cari index notifikasi yang diklik dalam daftar semua notifikasi
        int notifIndex = -1;
        for (int i = 0; i < allNotifications.length; i++) {
          if (allNotifications[i].id == notif.id) {
            notifIndex = i;
            break;
          }
        }
        
        debugPrint('Clicked notification index: $notifIndex');
        
        // Gunakan index untuk mencocokkan dengan quiz attempt
        if (notifIndex >= 0 && notifIndex < dashboard.recentQuizHistory.length) {
          targetAttempt = dashboard.recentQuizHistory[notifIndex];
          debugPrint('Matched by index: "${targetAttempt.quizTitle}" (ID: ${targetAttempt.quizId})');
        }
      }
      
      // 4. Fallback: cari berdasarkan kecocokan title
      if (targetAttempt == null) {
        final notifTextLower = '${notif.title} ${notif.body}'.toLowerCase();
        
        for (var attempt in dashboard.recentQuizHistory) {
          final attemptTitleLower = attempt.quizTitle.toLowerCase();
          
          if (notifTextLower.contains(attemptTitleLower) || 
              attemptTitleLower.contains(notifTextLower)) {
            targetAttempt = attempt;
            debugPrint('Matched by title: "${attempt.quizTitle}" (ID: ${attempt.quizId})');
            break;
          }
        }
      }
      
      // 5. Fallback terakhir: gunakan quiz paling baru
      if (targetAttempt == null) {
        targetAttempt = dashboard.recentQuizHistory[0];
        debugPrint('Using most recent quiz: "${targetAttempt.quizTitle}" (ID: ${targetAttempt.quizId})');
      }
      
      // 6. Validasi dan buka quiz
      if (targetAttempt == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tidak dapat menemukan kuis yang sesuai.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      
      final quizId = targetAttempt.quizId;
      final quizTitle = targetAttempt.quizTitle;
      
      if (quizId == null || quizId <= 0) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ID kuis tidak valid dari server.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => QuizWelcomeScreen(
            quizId: quizId,
            quizTitle: quizTitle,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      debugPrint('Error opening quiz: $e');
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
