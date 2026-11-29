import 'package:flutter_test/flutter_test.dart';
import 'package:hilva/data/store.dart';
import 'package:hilva/models/filters.dart';

Entry _note(
  String id, {
  String? projectId,
  String status = 'Capturada',
  String title = 'Nota',
  String body = 'Contenido',
  String updatedAt = '2026-11-29T12:00:00Z',
  bool isLink = false,
  String? url,
  bool pinned = false,
  List<String> tags = const [],
}) => Entry(
  id: id,
  kind: 'note',
  revision: 1,
  baseRevision: 0,
  updatedAt: updatedAt,
  payload: {
    'title': title,
    'body': body,
    'projectId': projectId,
    'status': status,
    'isLink': isLink,
    'url': ?url,
    'pinned': pinned,
    'tags': tags,
  },
);

void main() {
  final sample = [
    _note('a', projectId: null, status: 'Capturada'),
    _note('b', projectId: 'p1', status: 'En desarrollo', pinned: true),
    _note('c', projectId: 'p1', status: 'Resuelta'),
    _note('d', projectId: null, status: 'Archivada'),
  ];

  test('unassigned filter returns only notes without project', () {
    final activeUnassigned = filterNotes(
      sample,
      projectFilter: const ProjectFilter.unassigned(),
      statusView: StatusView.active,
    );
    expect(activeUnassigned.map((e) => e.id), ['a']);

    final allUnassigned = filterNotes(
      sample,
      projectFilter: const ProjectFilter.unassigned(),
      statusView: StatusView.all,
    );
    expect(allUnassigned.map((e) => e.id), ['a', 'd']);
  });

  test('active status view excludes resolved and archived notes', () {
    final active = filterNotes(
      sample,
      projectFilter: const ProjectFilter.all(),
      statusView: StatusView.active,
    );
    expect(active.map((e) => e.id), ['b', 'a']);

    final resolved = filterNotes(
      sample,
      projectFilter: const ProjectFilter.all(),
      statusView: StatusView.resolved,
    );
    expect(resolved.map((e) => e.id), ['c']);

    final archived = filterNotes(
      sample,
      projectFilter: const ProjectFilter.all(),
      statusView: StatusView.archived,
    );
    expect(archived.map((e) => e.id), ['d']);
  });

  test('formatRelativeTime formats recent and older timestamps', () {
    final now = DateTime(2026, 11, 29, 14, 0);
    expect(
      formatRelativeTime(
        now.subtract(const Duration(seconds: 20)).toUtc().toIso8601String(),
        now: now,
      ),
      'Ahora',
    );
    expect(
      formatRelativeTime(
        now.subtract(const Duration(minutes: 12)).toUtc().toIso8601String(),
        now: now,
      ),
      'Hace 12 min',
    );
    expect(
      formatRelativeTime(
        now.subtract(const Duration(hours: 3)).toUtc().toIso8601String(),
        now: now,
      ),
      'Hace 3 h',
    );
    expect(
      formatRelativeTime(
        DateTime(2026, 11, 28, 20, 0).toUtc().toIso8601String(),
        now: now,
      ),
      'Ayer',
    );
    expect(
      formatRelativeTime(
        DateTime(2026, 11, 10, 10, 0).toUtc().toIso8601String(),
        now: now,
      ),
      '10 nov',
    );
  });
}
