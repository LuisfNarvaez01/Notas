import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/store.dart';
import '../../models/filters.dart';
import '../../services/lan_service.dart';
import '../../services/link_service.dart';
import '../../services/native_service.dart';
import '../note_selection.dart';
import '../settings.dart';
import '../theme.dart';
import '../widgets/note_card.dart';
import '../widgets/note_editor.dart';
import '../widgets/projects_view.dart';
import '../widgets/quick_composer.dart';

class WorkspaceScreen extends StatefulWidget {
  final Store store;
  final ThemeMode mode;
  final ValueChanged<ThemeMode> onTheme;

  const WorkspaceScreen({
    super.key,
    required this.store,
    required this.mode,
    required this.onTheme,
  });

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen>
    with WidgetsBindingObserver {
  late final LanService lan;
  final linkService = LinkService();
  final search = TextEditingController();
  final searchFocus = FocusNode();
  final capture = TextEditingController();
  final captureFocus = FocusNode();
  final recorder = AudioRecorder();

  int section = 0;
  ProjectFilter listFilter = const ProjectFilter.all();
  StatusView statusView = StatusView.active;
  String? activeSubStatus;
  LinkPlatform? platformFilter;
  String? tagFilter;
  String? composerProjectId;
  String? selectedId;
  final selectedNotes = <String>{};
  bool selectingNotes = false;
  bool composerExpanded = false;
  String? clipboardUrl;

  DateTime? lastAutomaticSync;
  static const syncInterval = Duration(minutes: 5);
  bool recording = false, syncing = false;
  String? recordingPath;
  Timer? syncTimer;
  List<String> attachments = [];

  Store get store => widget.store;
  List<Entry> get projects =>
      store.records.where((e) => e.kind == 'project').toList();
  List<Entry> get allNotes =>
      store.records.where((e) => e.kind == 'note').toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    lan = LanService(store);
    lan.addListener(_onStoreOrLanChanged);
    store.addListener(_onStoreOrLanChanged);
    captureFocus.addListener(() {
      if (captureFocus.hasFocus) _refreshClipboardHint();
    });
    _initServices();
  }

  void _onStoreOrLanChanged() {
    if (!mounted) return;
    _syncWidgetCount();
    setState(() {});
  }

  void _syncWidgetCount() {
    final activeCount = allNotes
        .where((e) => e.status != 'Resuelta' && e.status != 'Archivada')
        .length;
    unawaited(NativeService.updateWidgetCount(activeCount));
  }

  Future<void> _initServices() async {
    try {
      await lan.start();
    } catch (_) {
      message(
        'No se pudo activar la conexión local. Puedes seguir guardando notas.',
      );
    }

    if (Platform.isWindows) {
      final storedTray = await store.setting('closeToTray');
      await NativeService.setCloseToTray(storedTray == null || storedTray == 'true');
    }

    NativeService.onCapture(_handleSharedText);
    NativeService.onAction(_handleQuickAction);
    NativeService.onInboxUpdated(() => unawaited(_drainInboxQueue()));
    NativeService.onImages((paths) async {
      for (final path in paths) {
        final saved = await store.addAttachment(path);
        try {
          await File(path).delete();
        } catch (_) {}
        if (mounted) {
          setState(() {
            section = 0;
            composerExpanded = true;
            attachments.add(saved);
          });
        }
      }
    });

    for (final path in await NativeService.initialImages()) {
      final saved = await store.addAttachment(path);
      try {
        await File(path).delete();
      } catch (_) {}
      if (mounted) {
        setState(() {
          section = 0;
          composerExpanded = true;
          attachments.add(saved);
        });
      }
    }

    final initial = await NativeService.initialText();
    if (initial != null && initial.isNotEmpty && mounted) {
      _handleSharedText(initial);
    }
    final action = await NativeService.initialAction();
    if (action != null && mounted) {
      _handleQuickAction(action);
    }

    await _drainInboxQueue();
    _syncWidgetCount();
    if (mounted) unawaited(sync(silent: true));
  }

  void _handleSharedText(String text) {
    if (!mounted || text.trim().isEmpty) return;
    setState(() {
      section = 0;
      composerExpanded = true;
      if (capture.text.trim().isEmpty) {
        capture.text = text.trim();
      } else if (!capture.text.contains(text.trim())) {
        capture.text = '${capture.text.trim()}\n\n${text.trim()}';
      }
    });
    captureFocus.requestFocus();
  }

  void _handleQuickAction(String action) {
    if (!mounted) return;
    setState(() {
      section = 0;
      composerExpanded = true;
    });
    if (action == 'voiceCapture') {
      if (!recording) unawaited(toggleRecord());
    } else if (action == 'pasteCapture') {
      unawaited(pasteFromClipboard());
    } else {
      captureFocus.requestFocus();
    }
  }

  Future<void> _drainInboxQueue() async {
    final beforeIds = allNotes.map((e) => e.id).toSet();
    final imported = await store.ingestPendingInboxQueue();
    if (imported > 0) {
      for (final note in allNotes) {
        if (!beforeIds.contains(note.id)) {
          final url =
              (note.payload['url'] as String?) ??
              LinkService.extractUrl(note.body);
          if (url != null) {
            unawaited(_enrichNoteLink(note, url));
          }
        }
      }
    }
  }

  Future<void> _enrichNoteLink(Entry note, String url) async {
    try {
      final meta = await linkService.fetchMetadata(url);
      final latest = store.find(note.id) ?? note;
      final shouldReplaceTitle =
          meta.title != null &&
          meta.title!.isNotEmpty &&
          (latest.title == url || latest.title == latest.body.trim());
      await store.save('note', {
        ...latest.payload,
        'title': shouldReplaceTitle ? meta.title! : latest.title,
        'linkMeta': meta.toJson(),
      }, id: latest.id);
    } catch (_) {}
  }

  Future<void> _refreshClipboardHint() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final url = LinkService.extractUrl(data?.text ?? '');
      if (mounted && url != clipboardUrl) {
        setState(() => clipboardUrl = url);
      }
    } catch (_) {}
  }

  Future<void> pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text?.trim() ?? '';
      if (raw.isEmpty) {
        message('No hay texto ni enlace en el portapapeles.');
        return;
      }
      setState(() {
        section = 0;
        composerExpanded = true;
        if (capture.text.trim().isEmpty) {
          capture.text = raw;
        } else if (!capture.text.contains(raw)) {
          capture.text = '${capture.text.trim()}\n$raw';
        }
      });
      captureFocus.requestFocus();
    } catch (_) {
      message('No se pudo leer el portapapeles.');
    }
  }

  void scheduleSync() {
    syncTimer?.cancel();
    if (mounted) syncTimer = Timer(syncInterval, () => sync(silent: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_drainInboxQueue());
      _refreshClipboardHint();
      if (lastAutomaticSync == null ||
          DateTime.now().difference(lastAutomaticSync!) >= syncInterval) {
        sync(silent: true);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.removeListener(_onStoreOrLanChanged);
    syncTimer?.cancel();
    lan.removeListener(_onStoreOrLanChanged);
    lan.dispose();
    linkService.dispose();
    capture.dispose();
    captureFocus.dispose();
    search.dispose();
    searchFocus.dispose();
    recorder.dispose();
    super.dispose();
  }

  void message(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> sync({bool silent = false}) async {
    if (!mounted || syncing) return;
    syncTimer?.cancel();
    if (!lan.paired) {
      if (!silent) message('Vincula tus dispositivos desde Ajustes.');
      scheduleSync();
      return;
    }
    lastAutomaticSync = DateTime.now();
    setState(() => syncing = true);
    try {
      await lan.sync();
      if (!silent) message('Tus notas están al día.');
    } catch (_) {
      if (!silent) {
        message('No se pudo sincronizar. Tus cambios siguen guardados aquí.');
      }
    } finally {
      if (mounted) setState(() => syncing = false);
      scheduleSync();
    }
  }

  Future<void> saveCapture() async {
    final text = capture.text.trim();
    if (text.isEmpty && attachments.isEmpty) return;
    try {
      final url = LinkService.extractUrl(text);
      final saved = await store.save('note', {
        'title': text.isEmpty ? 'Nota de voz o imagen' : text.split('\n').first,
        'body': text,
        'original': text,
        'projectId': composerProjectId,
        'tags': <String>[],
        'status': 'Capturada',
        'attachments': List<String>.from(attachments),
        'isLink': url != null,
        'url': ?url,
      });
      capture.clear();
      captureFocus.unfocus();
      setState(() {
        attachments = [];
        composerExpanded = false;
        clipboardUrl = null;
      });
      if (url != null) {
        unawaited(_enrichNoteLink(saved, url));
      }
      message('Guardado en este dispositivo.');
    } catch (_) {
      message('No se pudo guardar. El borrador sigue aquí.');
    }
  }

  void toggleNote(String id) => setState(() {
    selectingNotes = true;
    if (!selectedNotes.add(id)) selectedNotes.remove(id);
  });

  Future<void> copyNotes(List<Entry> notes) async {
    try {
      await Clipboard.setData(ClipboardData(text: notesPlainText(notes)));
      message('${notes.length} notas copiadas como texto.');
    } catch (_) {
      message('No se pudo copiar al portapapeles. Reintenta.');
    }
  }

  Future<void> attach() async {
    try {
      final result = await FilePicker.pickFile(type: FileType.image);
      if (result?.path != null) {
        final path = await store.addAttachment(result!.path!);
        setState(() {
          composerExpanded = true;
          attachments.add(path);
        });
      }
    } catch (e) {
      message('No se pudo adjuntar: $e');
    }
  }

  Future<void> toggleRecord() async {
    try {
      if (recording) {
        final path = await recorder.stop();
        setState(() {
          recording = false;
          if (path != null) attachments.add(path);
        });
      } else {
        if (!await recorder.hasPermission()) {
          message('Permite el micrófono para grabar.');
          return;
        }
        final dir = Directory(p.join(store.directory, 'attachments'));
        await dir.create(recursive: true);
        recordingPath = p.join(
          dir.path,
          'audio-${DateTime.now().millisecondsSinceEpoch}.m4a',
        );
        await recorder.start(const RecordConfig(), path: recordingPath!);
        setState(() {
          composerExpanded = true;
          recording = true;
        });
      }
    } catch (_) {
      message('No se pudo grabar el audio.');
    }
  }

  Future<void> _setNoteStatusWithUndo(Entry note, String newStatus) async {
    final prevStatus = note.status;
    await store.save('note', {
      ...note.payload,
      'status': newStatus,
    }, id: note.id);
    if (!mounted) return;
    if (selectedId == note.id &&
        !matchesStatusView(
          store.find(note.id) ?? note,
          statusView,
          activeSubStatus: activeSubStatus,
        )) {
      setState(() => selectedId = null);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Nota marcada como $newStatus.'),
          action: SnackBarAction(
            label: 'Deshacer',
            onPressed: () {
              final current = store.find(note.id);
              if (current != null) {
                unawaited(
                  store.save('note', {
                    ...current.payload,
                    'status': prevStatus,
                  }, id: current.id),
                );
              }
            },
          ),
        ),
      );
  }

  Future<void> _deleteNotePrompt(Entry note) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar esta nota?'),
        content: const Text(
          'La eliminación se sincronizará con tus dispositivos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Eliminar',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (yes == true) {
      await store.remove(note.id);
      if (selectedId == note.id && mounted) {
        setState(() => selectedId = null);
      }
    }
  }

  Future<void> projectDialog([Entry? entry]) async {
    final title = TextEditingController(text: entry?.title);
    final body = TextEditingController(text: entry?.body);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          entry == null ? 'Un nuevo proyecto' : 'Contexto del proyecto',
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del proyecto',
                    hintText: 'Por ejemplo, TubeDeck',
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: body,
                  maxLines: 9,
                  decoration: const InputDecoration(
                    labelText: 'Contexto para la IA',
                    hintText: 'Qué hace, quién lo usa, pantallas, términos y límites.',
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      const ClipboardData(
                        text:
                            'Resume este proyecto en máximo 1500 palabras: propósito, usuarios, pantallas y módulos, términos particulares, limitaciones, versión actual y fecha. Describe solo lo implementado. No incluyas secretos ni credenciales. Usaré esta ficha para contextualizar ideas y bugs.',
                      ),
                    );
                    message('Plantilla copiada para tu asistente.');
                  },
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copiar solicitud de contexto'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              if (title.text.trim().isEmpty) return;
              await store.save('project', {
                'title': title.text.trim(),
                'body': body.text,
                'contextHistory': [
                  ...?entry?.payload['contextHistory'] as List?,
                  if (entry != null)
                    {'body': entry.body, 'date': entry.updatedAt},
                ],
              }, id: entry?.id);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Guardar proyecto'),
          ),
        ],
      ),
    );
    title.dispose();
    body.dispose();
  }

  Future<void> _deleteProjectDialog(Entry project) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Eliminar "${project.title}"?'),
        content: const Text(
          'Sus notas no se borrarán: pasarán automáticamente a "Sin proyecto".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Eliminar proyecto',
              style: TextStyle(color: Theme.of(ctx).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (yes == true) {
      await store.removeProject(project.id);
      if (listFilter == ProjectFilter.specific(project.id)) {
        setState(() => listFilter = const ProjectFilter.all());
      }
      if (composerProjectId == project.id) {
        setState(() => composerProjectId = null);
      }
      message('Proyecto eliminado. Sus notas pasaron a Sin proyecto.');
    }
  }

  void _selectProjectFilter(ProjectFilter filter) {
    setState(() {
      listFilter = filter;
      if (filter.mode == ProjectFilterMode.specific) {
        composerProjectId = filter.projectId;
      } else if (filter.mode == ProjectFilterMode.unassigned) {
        composerProjectId = null;
      }
      section = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final notes = filterNotes(
      store.records,
      projectFilter: listFilter,
      statusView: statusView,
      activeSubStatus: activeSubStatus,
      linksOnly: section == 2,
      platformFilter: section == 2 ? platformFilter : null,
      tagFilter: tagFilter,
      query: search.text,
    );
    final selected = selectedId == null ? null : store.find(selectedId!);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          setState(() {
            section = 0;
            composerExpanded = true;
          });
          captureFocus.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () {
          if (section == 1 || section == 3) {
            setState(() => section = 0);
          }
          searchFocus.requestFocus();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (selectingNotes) {
            setState(() {
              selectingNotes = false;
              selectedNotes.clear();
            });
          } else if (selectedId != null && wide) {
            setState(() => selectedId = null);
          } else if (composerExpanded &&
              capture.text.trim().isEmpty &&
              attachments.isEmpty &&
              !recording) {
            captureFocus.unfocus();
            setState(() => composerExpanded = false);
          }
        },
      },
      child: Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              if (wide) _sideNav(),
              Expanded(
                child: Column(
                  children: [
                    _header(wide, notes.length),
                    Expanded(
                      child: section == 3
                          ? SettingsPanel(
                              store: store,
                              lan: lan,
                              mode: widget.mode,
                              onTheme: widget.onTheme,
                              onMessage: message,
                              onSync: () => sync(),
                            )
                          : section == 1
                          ? ProjectsView(
                              projects: projects,
                              notes: allNotes,
                              onOpenProject: (proj) => _selectProjectFilter(
                                ProjectFilter.specific(proj.id),
                              ),
                              onEditProject: (proj) => projectDialog(proj),
                              onDeleteProject: _deleteProjectDialog,
                            )
                          : Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      if (section == 0)
                                        QuickComposer(
                                          controller: capture,
                                          focusNode: captureFocus,
                                          projects: projects,
                                          selectedProjectId: composerProjectId,
                                          onProjectChanged: (v) => setState(
                                            () => composerProjectId = v,
                                          ),
                                          attachments: attachments,
                                          recording: recording,
                                          expanded: composerExpanded,
                                          onExpandChanged: (v) => setState(
                                            () => composerExpanded = v,
                                          ),
                                          onToggleRecord: toggleRecord,
                                          onAttachImage: attach,
                                          onRemoveAttachment: (a) {
                                            setState(
                                              () => attachments.remove(a),
                                            );
                                            unawaited(
                                              store.deleteUnreferencedAttachment(
                                                a,
                                              ),
                                            );
                                          },
                                          onSave: saveCapture,
                                          onPasteLink: pasteFromClipboard,
                                          clipboardUrl: clipboardUrl,
                                        ),
                                      _toolbar(wide, notes.length),
                                      if (!wide) _projectFilterChips(),
                                      _statusAndPlatformFilters(),
                                      if (tagFilter != null)
                                        _activeTagBanner(),
                                      if (selectingNotes)
                                        NoteSelectionBar(
                                          notes: notes,
                                          selected: selectedNotes,
                                          selecting: selectingNotes,
                                          onToggleMode: () => setState(() {
                                            selectingNotes = false;
                                            selectedNotes.clear();
                                          }),
                                          onSelectAll: () => setState(() {
                                            final all = notes.every(
                                              (n) => selectedNotes.contains(
                                                n.id,
                                              ),
                                            );
                                            for (final note in notes) {
                                              if (all) {
                                                selectedNotes.remove(note.id);
                                              } else {
                                                selectedNotes.add(note.id);
                                              }
                                            }
                                          }),
                                          onCopy: copyNotes,
                                        ),
                                      Expanded(
                                        child: notes.isEmpty
                                            ? _emptyState()
                                            : ListView.separated(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      16,
                                                      4,
                                                      16,
                                                      28,
                                                    ),
                                                itemCount: notes.length,
                                                separatorBuilder: (_, _) =>
                                                    const SizedBox(height: 8),
                                                itemBuilder: (ctx, i) =>
                                                    _buildNoteItem(
                                                      notes[i],
                                                      wide,
                                                    ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (wide && selected != null) ...[
                                  const VerticalDivider(width: 1),
                                  SizedBox(
                                    width: 460,
                                    child: NoteEditor(
                                      key: ValueKey(selected.id),
                                      entry: selected,
                                      store: store,
                                      onMessage: message,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: section,
                onDestinationSelected: (i) => setState(() {
                  section = i;
                  selectedId = null;
                }),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.inbox_outlined),
                    selectedIcon: Icon(Icons.inbox),
                    label: 'Bandeja',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.folder_outlined),
                    selectedIcon: Icon(Icons.folder),
                    label: 'Proyectos',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bookmarks_outlined),
                    selectedIcon: Icon(Icons.bookmarks),
                    label: 'Biblioteca',
                  ),
                  NavigationDestination(icon: Icon(Icons.tune), label: 'Ajustes'),
                ],
              ),
      ),
    );
  }

  Widget _buildNoteItem(Entry note, bool wide) {
    final project = note.projectId == null ? null : store.find(note.projectId!);
    final card = NoteCard(
      entry: note,
      projectName: project?.title,
      selected: selectingNotes
          ? selectedNotes.contains(note.id)
          : selectedId == note.id,
      selecting: selectingNotes,
      onTap: () {
        if (selectingNotes) {
          toggleNote(note.id);
          return;
        }
        if (wide) {
          setState(() => selectedId = note.id);
        } else {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Tu idea')),
                body: NoteEditor(
                  entry: note,
                  store: store,
                  onMessage: message,
                ),
              ),
            ),
          );
        }
      },
      onLongPress: () => toggleNote(note.id),
      onOpenUrl: (url) async {
        final uri = Uri.tryParse(url);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      onStatusChange: (status) => _setNoteStatusWithUndo(note, status),
      onTogglePin: () {
        final pinned = note.payload['pinned'] == true;
        unawaited(
          store.save('note', {...note.payload, 'pinned': !pinned}, id: note.id),
        );
      },
      onDelete: () => _deleteNotePrompt(note),
      onTagTap: (tag) => setState(() => tagFilter = tag),
    );

    if (selectingNotes ||
        note.status == 'Resuelta' ||
        note.status == 'Archivada') {
      return card;
    }

    final c = context.hilva;
    return Dismissible(
      key: ValueKey('dismiss-${note.id}'),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          color: c.successContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(Icons.task_alt_rounded, color: c.success),
            const SizedBox(width: 8),
            Text(
              'Resolver',
              style: TextStyle(color: c.success, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Archivar',
              style: TextStyle(
                color: c.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.inventory_2_outlined, color: c.onSurfaceVariant),
          ],
        ),
      ),
      onDismissed: (direction) {
        final nextStatus = direction == DismissDirection.startToEnd
            ? 'Resuelta'
            : 'Archivada';
        unawaited(_setNoteStatusWithUndo(note, nextStatus));
      },
      child: card,
    );
  }

  Widget _toolbar(bool wide, int count) {
    final c = context.hilva;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: TextField(
                controller: search,
                focusNode: searchFocus,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Buscar ideas, enlaces o #etiquetas…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: search.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Limpiar búsqueda',
                          onPressed: () {
                            search.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: selectingNotes ? c.primaryContainer : c.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selectingNotes ? c.primary : c.border,
              ),
            ),
            child: IconButton(
              tooltip: selectingNotes ? 'Salir de selección' : 'Seleccionar varias',
              onPressed: () => setState(() {
                selectingNotes = !selectingNotes;
                if (!selectingNotes) selectedNotes.clear();
              }),
              icon: Icon(
                selectingNotes ? Icons.close : Icons.checklist_rounded,
                size: 20,
                color: selectingNotes ? c.primary : c.onSurfaceVariant,
              ),
            ),
          ),
          if (wide) ...[
            const SizedBox(width: 8),
            Text('$count', style: Theme.of(context).textTheme.labelMedium),
          ],
        ],
      ),
    );
  }

  Widget _projectFilterChips() {
    final unassignedCount = allNotes
        .where(
          (e) =>
              (e.projectId == null || e.projectId!.isEmpty) &&
              matchesStatusView(e, statusView, activeSubStatus: activeSubStatus),
        )
        .length;
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: const Text('Todos'),
              selected: listFilter == const ProjectFilter.all(),
              onSelected: (_) =>
                  _selectProjectFilter(const ProjectFilter.all()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text('Sin proyecto ($unassignedCount)'),
              selected: listFilter == const ProjectFilter.unassigned(),
              onSelected: (_) =>
                  _selectProjectFilter(const ProjectFilter.unassigned()),
            ),
          ),
          for (final proj in projects)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(proj.title),
                selected: listFilter == ProjectFilter.specific(proj.id),
                onSelected: (_) =>
                    _selectProjectFilter(ProjectFilter.specific(proj.id)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statusAndPlatformFilters() {
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        children: [
          for (final (view, label) in [
            (StatusView.active, 'Activas'),
            (StatusView.resolved, 'Resueltas'),
            (StatusView.archived, 'Archivadas'),
            (StatusView.all, 'Todas'),
          ])
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(label),
                selected: statusView == view && activeSubStatus == null,
                onSelected: (_) => setState(() {
                  statusView = view;
                  activeSubStatus = null;
                }),
              ),
            ),
          if (statusView == StatusView.active && section == 0)
            for (final sub in activeNoteStatuses)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text(sub),
                  selected: activeSubStatus == sub,
                  onSelected: (selected) => setState(() {
                    statusView = StatusView.active;
                    activeSubStatus = selected ? sub : null;
                  }),
                ),
              ),
          if (section == 2) ...[
            const VerticalDivider(width: 14),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: const Text('Todas las redes'),
                selected: platformFilter == null,
                onSelected: (_) => setState(() => platformFilter = null),
              ),
            ),
            for (final p in LinkPlatform.values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  avatar: Icon(p.icon, size: 15),
                  label: Text(p.label),
                  selected: platformFilter == p,
                  onSelected: (sel) =>
                      setState(() => platformFilter = sel ? p : null),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _activeTagBanner() {
    final c = context.hilva;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Etiqueta: #$tagFilter',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => setState(() => tagFilter = null),
                  child: Icon(Icons.close, size: 15, color: c.primary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sideNav() {
    final c = context.hilva;
    final activeBase = allNotes.where(
      (e) => matchesStatusView(e, statusView, activeSubStatus: activeSubStatus),
    );
    final unassignedCount = activeBase
        .where((e) => e.projectId == null || e.projectId!.isEmpty)
        .length;

    return SizedBox(
      width: 232,
      child: Material(
        color: c.sidebar,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: c.border)),
          ),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 24, 20, 24),
            child: Row(
              children: [
                HilvaMark(size: 32, badged: true),
                SizedBox(width: 11),
                Text(
                  'hilva',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.1,
                  ),
                ),
              ],
            ),
          ),
          for (final (i, label, icon) in [
            (0, 'Bandeja', Icons.inbox_outlined),
            (1, 'Proyectos', Icons.folder_outlined),
            (2, 'Biblioteca', Icons.bookmarks_outlined),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: ListTile(
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                selected: section == i,
                selectedTileColor: c.primaryContainer,
                leading: Icon(icon, size: 20),
                title: Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                onTap: () => setState(() {
                  section = i;
                  selectedId = null;
                }),
              ),
            ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Text(
              'Tus espacios',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: [
                _spaceTile(
                  label: 'Todos',
                  count: activeBase.length,
                  icon: Icons.grid_view_rounded,
                  selected: listFilter == const ProjectFilter.all(),
                  onTap: () => _selectProjectFilter(const ProjectFilter.all()),
                ),
                _spaceTile(
                  label: 'Sin proyecto',
                  count: unassignedCount,
                  icon: Icons.inbox_rounded,
                  selected: listFilter == const ProjectFilter.unassigned(),
                  onTap: () =>
                      _selectProjectFilter(const ProjectFilter.unassigned()),
                ),
                for (final proj in projects)
                  _spaceTile(
                    label: proj.title,
                    count: activeBase
                        .where((n) => n.projectId == proj.id)
                        .length,
                    icon: Icons.circle_outlined,
                    selected: listFilter == ProjectFilter.specific(proj.id),
                    onTap: () => _selectProjectFilter(
                      ProjectFilter.specific(proj.id),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              dense: true,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: section == 3,
              selectedTileColor: c.primaryContainer,
              leading: const Icon(Icons.tune, size: 20),
              title: const Text(
                'Ajustes',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
              onTap: () => setState(() => section = 3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 4, 16, 18),
            child: Text(
              syncing ? 'Sincronizando…' : 'Guardado local activo',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }

  Widget _spaceTile({
    required String label,
    required int count,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.hilva;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      selected: selected,
      selectedColor: c.primary,
      leading: Icon(icon, size: 17),
      title: Text(
        label,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      trailing: Text(
        '$count',
        style: Theme.of(context).textTheme.labelSmall,
      ),
      onTap: onTap,
    );
  }

  Widget _header(bool wide, int count) => Padding(
    padding: EdgeInsets.fromLTRB(wide ? 20 : 16, 12, 12, 6),
    child: Row(
      children: [
        if (!wide) ...[
          const HilvaMark(size: 28, badged: true),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(
            ['Bandeja', 'Proyectos', 'Biblioteca', 'Ajustes'][section],
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        if (!wide && (section == 0 || section == 2))
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Text(
              '$count notas',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        IconButton(
          tooltip: 'Sincronizar',
          onPressed: syncing ? null : () => sync(),
          icon: Icon(syncing ? Icons.sync : Icons.cloud_sync_outlined),
        ),
        if (section == 1)
          IconButton(
            tooltip: 'Nuevo proyecto',
            onPressed: () => projectDialog(),
            icon: const Icon(Icons.add_rounded),
          ),
      ],
    ),
  );

  Widget _emptyState() {
    final c = context.hilva;
    final statusLabel = switch (statusView) {
      StatusView.active => 'notas activas',
      StatusView.resolved => 'notas resueltas',
      StatusView.archived => 'notas archivadas',
      StatusView.all => 'notas',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              section == 2 ? Icons.bookmark_border : Icons.edit_note_rounded,
              size: 44,
              color: c.primary,
            ),
            const SizedBox(height: 14),
            Text(
              search.text.isEmpty
                  ? 'Sin $statusLabel en esta vista'
                  : 'Sin coincidencias',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              search.text.isEmpty
                  ? 'Captura una idea arriba o comparte un enlace desde TikTok, Instagram o Facebook.'
                  : 'Prueba con otra palabra o cambia los filtros.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
