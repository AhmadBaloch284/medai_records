import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../models/report.dart';
import '../theme/app_theme.dart';

class ReportTile extends StatelessWidget {
  final Report report;
  final VoidCallback onOpen;
  final VoidCallback? onDelete;

  const ReportTile({
    super.key,
    required this.report,
    required this.onOpen,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final color = kCatColors[report.category] ?? AppColors.primary;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
        onTap: onOpen,
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.12),
          child: const Icon(LucideIcons.fileText, color: Colors.redAccent),
        ),
        title: Text(
          report.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          '${report.category}  •  ${formatDate(report.date)}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: onDelete == null
            ? Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child:
                    Text('AI', style: TextStyle(color: color, fontSize: 11)),
              )
            : IconButton(
                tooltip: 'Delete',
                icon: const Icon(LucideIcons.trash2,
                    color: AppColors.error),
                onPressed: onDelete,
              ),
        ),
      ),
    );
  }
}
