import 'package:flutter/material.dart';

import '../../data/store.dart';
import '../theme.dart';

class ProjectsView extends StatelessWidget {
  final List<Entry> projects;
  final List<Entry> notes;
  final ValueChanged<Entry> onOpenProject;
  final ValueChanged<Entry?> onEditProject;
  final ValueChanged<Entry> onDeleteProject;

  const ProjectsView({
    super.key,
    required this.projects,
    required this.notes,
    required this.onOpenProject,
    required this.onEditProject,
    required this.onDeleteProject,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (projects.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Aún no tienes proyectos',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Crea un proyecto con su ficha de contexto para que la IA entienda tu código o negocio sin repetirlo en cada nota.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => onEditProject(null),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Crear primer proyecto'),
                ),
              ],
            ),
          ),
        for (final project in projects) ...[
          _ProjectCard(
            project: project,
            activeCount: notes
                .where(
                  (n) =>
                      n.projectId == project.id &&
                      n.status != 'Resuelta' &&
                      n.status != 'Archivada',
                )
                .length,
            onOpen: () => onOpenProject(project),
            onEdit: () => onEditProject(project),
            onDelete: () => onDeleteProject(project),
          ),
          const SizedBox(height: 10),
        ],
        if (projects.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => onEditProject(null),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nuevo proyecto'),
            ),
          ),
        ],
      ],
    );
  }
}

class _ProjectCard extends StatelessWidget {
  final Entry project;
  final int activeCount;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProjectCard({
    required this.project,
    required this.activeCount,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.folder_outlined, color: c.primary, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            project.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: c.surfaceAlt,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$activeCount activas',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      project.body.trim().isEmpty
                          ? 'Sin ficha de contexto todavía'
                          : project.body.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Editar contexto',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
              IconButton(
                tooltip: 'Eliminar proyecto',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
