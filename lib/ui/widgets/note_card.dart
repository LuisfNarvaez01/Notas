import 'package:flutter/material.dart';

import '../../data/store.dart';
import '../../models/filters.dart';
import '../../services/link_service.dart';
import '../theme.dart';

class NoteCard extends StatelessWidget {
  final Entry entry;
  final String? projectName;
  final bool selected;
  final bool selecting;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<String>? onOpenUrl;
  final ValueChanged<String>? onStatusChange;
  final VoidCallback? onTogglePin;
  final VoidCallback? onDelete;
  final ValueChanged<String>? onTagTap;

  const NoteCard({
    super.key,
    required this.entry,
    required this.projectName,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onLongPress,
    this.onOpenUrl,
    this.onStatusChange,
    this.onTogglePin,
    this.onDelete,
    this.onTagTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final url =
        (entry.payload['url'] as String?) ?? LinkService.extractUrl(entry.body);
    final rawMeta = entry.payload['linkMeta'];
    final linkMeta = rawMeta is Map
        ? LinkMetadata.fromJson(Map<String, dynamic>.from(rawMeta))
        : null;
    final platform = url != null ? LinkService.detectPlatform(url) : null;
    final isAudio =
        entry.attachments.any((a) => a.toLowerCase().endsWith('.m4a'));
    final pinned = entry.payload['pinned'] == true;
    final (statusFg, statusBg, _) = statusPalette(entry.status, dark);

    final displayTitle = (linkMeta?.title != null &&
            linkMeta!.title!.isNotEmpty &&
            (entry.title == url || entry.title == entry.body.trim()))
        ? linkMeta.title!
        : entry.title;

    final preview = _previewText(entry, linkMeta, url);
    final relTime = formatRelativeTime(entry.updatedAt);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? c.primaryContainer.withValues(alpha: .42) : c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? c.primary : c.border,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selecting)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Checkbox(
                        value: selected,
                        onChanged: (_) => onTap(),
                        visualDensity: VisualDensity.compact,
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 10),
                      child: Icon(
                        platform?.icon ??
                            (isAudio
                                ? Icons.graphic_eq_rounded
                                : Icons.notes_rounded),
                        size: 18,
                        color: c.primary,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (pinned)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 2),
                      child: Icon(
                        Icons.push_pin_rounded,
                        size: 15,
                        color: c.primary,
                      ),
                    ),
                  if (entry.payload['conflict_of'] != null)
                    const Padding(
                      padding: EdgeInsets.only(left: 4, top: 2),
                      child: Tooltip(
                        message: 'Revisar versiones en conflicto',
                        child: Icon(Icons.difference_outlined, size: 16),
                      ),
                    ),
                  if (url != null && onOpenUrl != null)
                    IconButton(
                      tooltip: 'Abrir enlace (${platform!.label})',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      onPressed: () => onOpenUrl!(url),
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        size: 17,
                        color: c.primary,
                      ),
                    ),
                  if (onStatusChange != null || onDelete != null)
                    PopupMenuButton<String>(
                      tooltip: 'Acciones rápidas',
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        color: c.onSurfaceVariant,
                      ),
                      onSelected: (action) {
                        switch (action) {
                          case 'pin':
                            onTogglePin?.call();
                            break;
                          case 'resolve':
                            onStatusChange?.call('Resuelta');
                            break;
                          case 'archive':
                            onStatusChange?.call('Archivada');
                            break;
                          case 'restore':
                            onStatusChange?.call('Capturada');
                            break;
                          case 'delete':
                            onDelete?.call();
                            break;
                        }
                      },
                      itemBuilder: (_) => [
                        if (onTogglePin != null)
                          PopupMenuItem(
                            value: 'pin',
                            child: Text(pinned ? 'Desfijar' : 'Fijar arriba'),
                          ),
                        if (entry.status != 'Resuelta' &&
                            onStatusChange != null)
                          const PopupMenuItem(
                            value: 'resolve',
                            child: Text('Marcar resuelta'),
                          ),
                        if (entry.status != 'Archivada' &&
                            onStatusChange != null)
                          const PopupMenuItem(
                            value: 'archive',
                            child: Text('Archivar'),
                          ),
                        if ((entry.status == 'Resuelta' ||
                                entry.status == 'Archivada') &&
                            onStatusChange != null)
                          const PopupMenuItem(
                            value: 'restore',
                            child: Text('Volver a bandeja'),
                          ),
                        if (onDelete != null)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                      ],
                    ),
                ],
              ),
              if (preview.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Pill(
                    label: projectName ?? 'Sin proyecto',
                    fg: projectName != null ? c.primary : c.onSurfaceVariant,
                    bg: projectName != null
                        ? c.primaryContainer.withValues(alpha: .7)
                        : c.surfaceAlt,
                  ),
                  _Pill(label: entry.status, fg: statusFg, bg: statusBg),
                  if (platform != null)
                    _Pill(
                      label: platform.label,
                      fg: c.onSurfaceVariant,
                      bg: c.surfaceAlt,
                    ),
                  for (final tag in entry.tags.take(3))
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: onTagTap == null ? null : () => onTagTap!(tag),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          '#$tag',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                  if (entry.attachments.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.attach_file_rounded,
                          size: 13,
                          color: c.onSurfaceVariant,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${entry.attachments.length}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  if (relTime.isNotEmpty)
                    Text(
                      '· $relTime',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _previewText(Entry entry, LinkMetadata? meta, String? url) {
    final body = entry.body.trim();
    if (meta?.description != null &&
        meta!.description!.isNotEmpty &&
        (body == url || body == entry.title)) {
      return meta.description!;
    }
    if (body == entry.title) return '';
    return body;
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color fg;
  final Color bg;

  const _Pill({required this.label, required this.fg, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
