import '../data/store.dart';
import '../services/link_service.dart';

enum ProjectFilterMode { all, unassigned, specific }

class ProjectFilter {
  final ProjectFilterMode mode;
  final String? projectId;

  const ProjectFilter._(this.mode, this.projectId);
  const ProjectFilter.all() : this._(ProjectFilterMode.all, null);
  const ProjectFilter.unassigned() : this._(ProjectFilterMode.unassigned, null);
  const ProjectFilter.specific(String id)
      : this._(ProjectFilterMode.specific, id);

  bool matches(Entry entry) {
    switch (mode) {
      case ProjectFilterMode.all:
        return true;
      case ProjectFilterMode.unassigned:
        return entry.projectId == null || entry.projectId!.isEmpty;
      case ProjectFilterMode.specific:
        return entry.projectId == projectId;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ProjectFilter &&
      other.mode == mode &&
      other.projectId == projectId;

  @override
  int get hashCode => Object.hash(mode, projectId);
}

enum StatusView { active, resolved, archived, all }

const activeNoteStatuses = <String>[
  'Capturada',
  'Por aclarar',
  'Lista',
  'En desarrollo',
];

const allNoteStatuses = <String>[
  'Capturada',
  'Por aclarar',
  'Lista',
  'En desarrollo',
  'Resuelta',
  'Archivada',
];

bool matchesStatusView(
  Entry entry,
  StatusView view, {
  String? activeSubStatus,
}) {
  switch (view) {
    case StatusView.active:
      if (entry.status == 'Resuelta' || entry.status == 'Archivada') {
        return false;
      }
      if (activeSubStatus != null && activeSubStatus.isNotEmpty) {
        return entry.status == activeSubStatus;
      }
      return true;
    case StatusView.resolved:
      return entry.status == 'Resuelta';
    case StatusView.archived:
      return entry.status == 'Archivada';
    case StatusView.all:
      return true;
  }
}

List<Entry> filterNotes(
  List<Entry> records, {
  ProjectFilter projectFilter = const ProjectFilter.all(),
  StatusView statusView = StatusView.active,
  String? activeSubStatus,
  bool linksOnly = false,
  LinkPlatform? platformFilter,
  String? tagFilter,
  String query = '',
}) {
  final q = query.trim().toLowerCase();
  final filtered = records.where((e) {
    if (e.kind != 'note') return false;
    if (!projectFilter.matches(e)) return false;
    if (!matchesStatusView(e, statusView, activeSubStatus: activeSubStatus)) {
      return false;
    }
    final url = (e.payload['url'] as String?) ?? LinkService.extractUrl(e.body);
    final hasLink = e.payload['isLink'] == true || url != null;
    if (linksOnly && !hasLink) return false;
    if (platformFilter != null) {
      if (url == null) return false;
      if (LinkService.detectPlatform(url) != platformFilter) return false;
    }
    if (tagFilter != null && tagFilter.isNotEmpty) {
      final matchesTag = e.tags.any(
        (t) => t.toLowerCase() == tagFilter.toLowerCase(),
      );
      if (!matchesTag) return false;
    }
    if (q.isNotEmpty) {
      final linkMeta = e.payload['linkMeta'] as Map?;
      final metaText = linkMeta == null
          ? ''
          : '${linkMeta['title'] ?? ''} ${linkMeta['domain'] ?? ''} ${linkMeta['author'] ?? ''}';
      final haystack =
          '${e.title} ${e.body} ${e.tags.join(' ')} $metaText'.toLowerCase();
      if (!haystack.contains(q)) return false;
    }
    return true;
  }).toList();

  filtered.sort((a, b) {
    final aPinned = a.payload['pinned'] == true ? 1 : 0;
    final bPinned = b.payload['pinned'] == true ? 1 : 0;
    if (aPinned != bPinned) return bPinned.compareTo(aPinned);
    return b.updatedAt.compareTo(a.updatedAt);
  });
  return filtered;
}

String formatRelativeTime(String isoUtc, {DateTime? now}) {
  final parsed = DateTime.tryParse(isoUtc)?.toLocal();
  if (parsed == null) return '';
  final ref = (now ?? DateTime.now()).toLocal();
  final diff = ref.difference(parsed);
  if (diff.inSeconds < 60) return 'Ahora';
  if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
  if (diff.inHours < 24 && parsed.day == ref.day) {
    return 'Hace ${diff.inHours} h';
  }
  final yesterday = ref.subtract(const Duration(days: 1));
  if (parsed.year == yesterday.year &&
      parsed.month == yesterday.month &&
      parsed.day == yesterday.day) {
    return 'Ayer';
  }
  const months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];
  return '${parsed.day} ${months[parsed.month - 1]}';
}
