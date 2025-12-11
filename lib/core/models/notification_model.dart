class NotificationModel {
  final int id;
  final String title;
  final String body;
  final String type;
  bool isRead;
  final String createdAt;
  final Map<String, dynamic>? extra;

  NotificationModel({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.isRead,
    required this.createdAt,
    this.extra,
  });

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: json['id'],
      title: json['title'],
      body: json['body'],
      type: json['type'] ?? 'info',
      isRead: (json['is_read'] == 1),
      createdAt: json['created_at'],
      extra: json['extra'] != null
          ? Map<String, dynamic>.from(json['extra'])
          : null,
    );
  }
}
