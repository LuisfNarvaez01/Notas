import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../data/store.dart';
import '../../models/filters.dart';
import '../../services/ai_service.dart';
import '../../services/link_service.dart';
import '../../services/native_service.dart';
import '../theme.dart';

class NoteEditor extends StatefulWidget {
  final Entry entry;
  final Store store;
  final ValueChanged<String> onMessage;
  final AiService Function() aiFactory;
  final LinkService Function() linkFactory;

  const NoteEditor({
    super.key,
    required this.entry,
    required this.store,
    required this.onMessage,
    this.aiFactory = AiService.new,
    this.linkFactory = LinkService.new,
  });

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late TextEditingController title, body, tags, prompt, clarifyDraft;
  late Entry entry;
  late final AiService _ai;
  late final LinkService _linkService;
  bool busy = false, dirty = false;
  int aiTab = 0;

  @override
  void initState() {
    super.initState();
    entry = widget.entry;
    _ai = widget.aiFactory();
    _linkService = widget.linkFactory();
    title = TextEditingController(text: entry.title);
    body = TextEditingController(text: entry.body);
    tags = TextEditingController(text: entry.tags.join(', '));
    prompt = TextEditingController(
      text: entry.payload['prompt'] as String? ?? '',
    );
    clarifyDraft = TextEditingController(
      text: entry.payload['clarificationDraft'] as String? ?? '',
    );
    for (final c in [title, body, tags, prompt, clarifyDraft]) {
      c.addListener(_onChanged);
    }
  }

  void _onChanged() {
    if (mounted && !dirty) setState(() => dirty = true);
  }

  @override
  void dispose() {
    final snapshotTitle = title.text;
    final snapshotBody = body.text;
    final snapshotTags = tags.text;
    final snapshotPrompt = prompt.text;
    final snapshotClarify = clarifyDraft.text;
    final shouldSave = dirty;

    for (final c in [title, body, tags, prompt, clarifyDraft]) {
      c.removeListener(_onChanged);
      c.dispose();
    }
    _ai.dispose();
    _linkService.dispose();

    if (shouldSave) {
      unawaited(
        _persistSnapshot(
          titleText: snapshotTitle,
          bodyText: snapshotBody,
          tagsText: snapshotTags,
          promptText: snapshotPrompt,
          clarifyDraftText: snapshotClarify,
        ),
      );
    }
    super.dispose();
  }

  Future<void> _persistSnapshot({
    required String titleText,
    required String bodyText,
    required String tagsText,
    required String promptText,
    required String clarifyDraftText,
    Map<String, dynamic>? extraPayload,
  }) async {
    final extractedUrl = LinkService.extractUrl(bodyText);
    final oldPrompt = entry.payload['prompt'] as String?;
    final history = List<dynamic>.from(
      entry.payload['promptHistory'] as List? ?? const [],
    );
    if (oldPrompt != null && oldPrompt.isNotEmpty && promptText != oldPrompt) {
      history.add({'text': oldPrompt, 'date': entry.updatedAt});
      if (history.length > 20) {
        history.removeRange(0, history.length - 20);
      }
    }

    final saved = await widget.store.save('note', {
      ...entry.payload,
      ...?extraPayload,
      'title': titleText.trim().isEmpty ? 'Sin título' : titleText.trim(),
      'body': bodyText,
      'tags': tagsText
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      'prompt': promptText,
      'promptHistory': history,
      'clarificationDraft': clarifyDraftText,
      'isLink': extractedUrl != null,
      if (extractedUrl != null) 'url': extractedUrl else 'url': null,
    }, id: entry.id);
    entry = saved;
  }

  Future<void> save({Map<String, dynamic>? extraPayload}) async {
    await _persistSnapshot(
      titleText: title.text,
      bodyText: body.text,
      tagsText: tags.text,
      promptText: prompt.text,
      clarifyDraftText: clarifyDraft.text,
      extraPayload: extraPayload,
    );
    if (mounted) setState(() => dirty = false);
  }

  Future<({String provider, String key, String model, String context})>
  _aiConfig() async {
    const secure = FlutterSecureStorage();
    final provider = await widget.store.setting('provider') ?? 'groq';
    final key = await secure.read(key: '${provider}Key') ?? '';
    final model =
        await widget.store.setting('${provider}Model') ??
        (provider == 'groq'
            ? AiService.defaultGroqModel
            : AiService.defaultGeminiModel);
    if (key.isEmpty) {
      throw const AiException('Añade tu API key en Ajustes.');
    }
    final contextText = entry.projectId == null
        ? ''
        : widget.store.find(entry.projectId!)?.body ?? '';
    return (provider: provider, key: key, model: model, context: contextText);
  }

  Future<void> _runAi(String kind) async {
    await save();
    setState(() => busy = true);
    try {
      final cfg = await _aiConfig();
      if (kind == 'organize') {
        final response = await _ai.run(
          provider: cfg.provider,
          apiKey: cfg.key,
          model: cfg.model,
          instruction:
              'Organiza todas las viñetas de esta nota por tema, conserva cada detalle, propone un título breve y etiquetas útiles. Si contiene un enlace, solo describe lo que diga el usuario o los metadatos provistos: no inventes contenido. Señala ambigüedades sin inventar. Devuelve texto legible en español.',
          text: body.text,
          context: cfg.context,
        );
        if (!mounted) return;
        await save(extraPayload: {'aiOrganized': response});
        setState(() => aiTab = 0);
      } else if (kind == 'link') {
        final url =
            LinkService.extractUrl(body.text) ??
            entry.payload['url'] as String?;
        if (url == null) return;
        final meta = await _linkService.fetchMetadata(url);
        final payloadForAi = StringBuffer()
          ..writeln('URL: $url')
          ..writeln('Plataforma: ${meta.platform.label}')
          ..writeln('Metadatos accesibles: ${meta.accessible ? 'sí' : 'no'}');
        if (meta.title != null) payloadForAi.writeln('Título: ${meta.title}');
        if (meta.author != null) payloadForAi.writeln('Autor: ${meta.author}');
        if (meta.description != null) {
          payloadForAi.writeln('Descripción: ${meta.description}');
        }
        if (meta.snippet != null) {
          payloadForAi.writeln('Extracto: ${meta.snippet}');
        }
        payloadForAi.writeln('Nota del usuario:\n${body.text}');
        final response = await _ai.run(
          provider: cfg.provider,
          apiKey: cfg.key,
          model: cfg.model,
          instruction:
              'Analiza este enlace guardado con los datos disponibles en español. Estructura la respuesta en 3 bloques breves: 1) De qué habla, 2) Lo más importante, 3) Palabras clave (separadas por coma). Si los metadatos dicen que no fue accesible, dilo claramente sin inventar el contenido del video y básate solo en el texto del usuario.',
          text: payloadForAi.toString(),
          context: cfg.context,
        );
        if (!mounted) return;
        await save(
          extraPayload: {
            'linkMeta': meta.toJson(),
            'aiLinkAnalysis': response,
          },
        );
        setState(() => aiTab = 0);
      } else if (kind == 'questions') {
        final response = await _ai.run(
          provider: cfg.provider,
          apiKey: cfg.key,
          model: cfg.model,
          instruction:
              'Formula hasta 5 preguntas breves y numeradas para aclarar ambigüedades de esta nota. No repitas lo que ya se sabe. Luego ofrece sugerencias opcionales claramente separadas.',
          text: body.text,
          context: cfg.context,
        );
        if (!mounted) return;
        await save(extraPayload: {'aiQuestions': response});
        setState(() => aiTab = 1);
      } else if (kind == 'integrate_answers') {
        final answers = clarifyDraft.text.trim();
        if (answers.isEmpty) {
          widget.onMessage('Escribe tus respuestas antes de integrarlas.');
          return;
        }
        final questions = _questionsText() ?? '';
        final combinedInput = StringBuffer()
          ..writeln('Nota actual:\n${body.text}')
          ..writeln()
          ..writeln('Preguntas de aclaración:\n$questions')
          ..writeln()
          ..writeln('Respuestas del usuario:\n$answers');
        final response = await _ai.run(
          provider: cfg.provider,
          apiKey: cfg.key,
          model: cfg.model,
          instruction:
              'Integra las respuestas del usuario en una versión más clara y completa de la nota en español. Conserva todos los datos originales, enlaces y decisiones sin inventar detalles nuevos. Devuelve solo el texto actualizado de la nota.',
          text: combinedInput.toString(),
          context: cfg.context,
        );
        if (!mounted) return;
        final history = List<dynamic>.from(
          entry.payload['clarificationHistory'] as List? ?? const [],
        )..add({
          'questions': questions,
          'answers': answers,
          'date': DateTime.now().toUtc().toIso8601String(),
        });
        body.text = response;
        clarifyDraft.clear();
        await save(
          extraPayload: {
            'clarificationHistory': history,
            'clarificationDraft': '',
          },
        );
        widget.onMessage('Respuestas integradas a tu nota.');
      } else if (kind == 'prompt') {
        final history = (entry.payload['clarificationHistory'] as List? ?? [])
            .map((h) => 'P: ${h['questions']}\nR: ${h['answers']}')
            .join('\n\n');
        final input = history.isEmpty
            ? body.text
            : '${body.text}\n\nAclaraciones confirmadas:\n$history';
        final response = await _ai.run(
          provider: cfg.provider,
          apiKey: cfg.key,
          model: cfg.model,
          instruction:
              'Redacta un prompt de implementación en español con objetivo, contexto, requisitos explícitos, criterios de aceptación y dudas pendientes. Conserva cada requisito. Distingue sugerencias opcionales. No inventes respuestas ni afirmes conocer código.',
          text: input,
          context: cfg.context,
        );
        if (!mounted) return;
        prompt.text = response;
        await save();
        setState(() => aiTab = 2);
      }
    } catch (e) {
      if (mounted) widget.onMessage('$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _appendAnswersWithoutAi() async {
    final answers = clarifyDraft.text.trim();
    if (answers.isEmpty) return;
    final questions = _questionsText() ?? '';
    final history = List<dynamic>.from(
      entry.payload['clarificationHistory'] as List? ?? const [],
    )..add({
      'questions': questions,
      'answers': answers,
      'date': DateTime.now().toUtc().toIso8601String(),
    });
    body.text = '${body.text.trim()}\n\nAclaraciones:\n$answers'.trim();
    clarifyDraft.clear();
    await save(
      extraPayload: {'clarificationHistory': history, 'clarificationDraft': ''},
    );
    widget.onMessage('Respuestas añadidas a la nota.');
  }

  Future<void> _transcribe(String path) async {
    setState(() => busy = true);
    try {
      final key = await const FlutterSecureStorage().read(key: 'groqKey') ?? '';
      if (key.isEmpty) {
        throw const AiException('Configura tu API key de Groq para transcribir.');
      }
      final text = await _ai.transcribe(apiKey: key, path: path);
      body.text = '${body.text}\n$text'.trim();
      await save();
      widget.onMessage('Audio transcrito.');
    } catch (e) {
      if (mounted) widget.onMessage('$e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openAttachment(String path) async {
    if (!await File(path).exists()) {
      widget.onMessage('El archivo local no está disponible.');
      return;
    }
    if (path.toLowerCase().endsWith('.m4a')) {
      if (Platform.isAndroid) {
        await NativeService.openFile(path);
      } else {
        await launchUrl(Uri.file(path));
      }
    } else if (mounted) {
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: InteractiveViewer(child: Image.file(File(path))),
        ),
      );
    }
  }

  String? _organizedText() {
    final explicit = entry.payload['aiOrganized'] as String?;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (entry.payload['lastAiKind'] == 'organize') {
      return entry.payload['lastAiResult'] as String?;
    }
    return null;
  }

  String? _questionsText() {
    final explicit = entry.payload['aiQuestions'] as String?;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (entry.payload['lastAiKind'] == 'questions') {
      return entry.payload['lastAiResult'] as String?;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    final projects = widget.store.records
        .where((e) => e.kind == 'project')
        .toList();
    final validProjectId = projects.any((p) => p.id == entry.projectId)
        ? entry.projectId
        : null;
    final url =
        LinkService.extractUrl(body.text) ?? entry.payload['url'] as String?;
    final rawMeta = entry.payload['linkMeta'];
    final linkMeta = rawMeta is Map
        ? LinkMetadata.fromJson(Map<String, dynamic>.from(rawMeta))
        : null;
    final pinned = entry.payload['pinned'] == true;

    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await save();
        if (context.mounted) Navigator.pop(context);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          _buildHeader(context, c, pinned),
          const SizedBox(height: 14),
          if (url != null) ...[
            _buildLinkCard(context, c, url, linkMeta),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: title,
            maxLines: null,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: const InputDecoration(labelText: 'Título'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: body,
            minLines: 4,
            maxLines: 14,
            decoration: const InputDecoration(labelText: 'Tu nota'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: allNoteStatuses.contains(entry.status)
                      ? entry.status
                      : 'Capturada',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: allNoteStatuses
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (s) async {
                    if (s == null) return;
                    await save(extraPayload: {'status': s});
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: validProjectId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Proyecto'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'Sin proyecto',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...projects.map(
                      (e) => DropdownMenuItem<String?>(
                        value: e.id,
                        child: Text(e.title, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ],
                  onChanged: (v) async {
                    await save(extraPayload: {'projectId': v});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: tags,
            decoration: const InputDecoration(
              labelText: 'Etiquetas',
              hintText: 'reproducción, bug, tiktok',
            ),
          ),
          if (entry.attachments.isNotEmpty) ...[
            const SizedBox(height: 14),
            _buildAttachments(context, c),
          ],
          const SizedBox(height: 22),
          _buildAiWorkbench(context, c, url),
          const SizedBox(height: 20),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Nota original (conservada intacta)',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  entry.payload['original'] as String? ?? entry.body,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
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
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
                if (yes == true) {
                  await widget.store.remove(entry.id);
                  if (context.mounted && Navigator.canPop(context)) {
                    Navigator.pop(context);
                  }
                }
              },
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.error,
              ),
              label: Text(
                'Eliminar nota',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, HilvaColors c, bool pinned) {
    final isDone = entry.status == 'Resuelta' || entry.status == 'Archivada';
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      alignment: WrapAlignment.spaceBetween,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (!isDone) ...[
              OutlinedButton.icon(
                onPressed: () async {
                  await save(extraPayload: {'status': 'Resuelta'});
                  widget.onMessage('Movida a Resueltas.');
                },
                icon: const Icon(Icons.task_alt_rounded, size: 17),
                label: const Text('Resolver'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await save(extraPayload: {'status': 'Archivada'});
                  widget.onMessage('Movida a Archivadas.');
                },
                icon: const Icon(Icons.inventory_2_outlined, size: 17),
                label: const Text('Archivar'),
              ),
            ] else
              OutlinedButton.icon(
                onPressed: () async {
                  await save(extraPayload: {'status': 'Capturada'});
                  widget.onMessage('Restaurada a la bandeja.');
                },
                icon: const Icon(Icons.unarchive_outlined, size: 17),
                label: const Text('Restaurar'),
              ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: pinned ? 'Desfijar nota' : 'Fijar arriba',
              onPressed: () => save(extraPayload: {'pinned': !pinned}),
              icon: Icon(
                pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                size: 19,
                color: pinned ? c.primary : c.onSurfaceVariant,
              ),
            ),
            TextButton.icon(
              onPressed: () => save(),
              icon: Icon(
                dirty ? Icons.save_outlined : Icons.check_rounded,
                size: 17,
              ),
              label: Text(dirty ? 'Guardar' : 'Guardado'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLinkCard(
    BuildContext context,
    HilvaColors c,
    String url,
    LinkMetadata? meta,
  ) {
    final platform = LinkService.detectPlatform(url);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(platform.icon, size: 18, color: c.primary),
              const SizedBox(width: 8),
              Text(
                platform.label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: c.primary,
                ),
              ),
              if (meta != null && meta.domain.isNotEmpty) ...[
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '· ${meta.domain}',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ] else
                const Spacer(),
            ],
          ),
          if (meta?.title != null && meta!.title!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(meta.title!, style: Theme.of(context).textTheme.titleMedium),
          ],
          if (meta?.author != null && meta!.author!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Por ${meta.author}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (meta != null && !meta.accessible) ...[
            const SizedBox(height: 6),
            Text(
              'Esta red limita la lectura automática del video. Abre el enlace directo o añade unas palabras clave abajo.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _openExternalUrl(url),
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
                label: const Text('Abrir enlace'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _runAi('link'),
                icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                label: const Text('Analizar enlace'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAttachments(BuildContext context, HilvaColors c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Adjuntos', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        for (final f in entry.attachments)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                if (!f.toLowerCase().endsWith('.m4a') && File(f).existsSync())
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(f),
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  )
                else
                  Icon(
                    f.toLowerCase().endsWith('.m4a')
                        ? Icons.graphic_eq_rounded
                        : Icons.image_outlined,
                    color: c.primary,
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p.basename(f),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: () => _openAttachment(f),
                  child: Text(
                    f.toLowerCase().endsWith('.m4a') ? 'Escuchar' : 'Ver',
                  ),
                ),
                if (f.toLowerCase().endsWith('.m4a'))
                  TextButton(
                    onPressed: busy ? null : () => _transcribe(f),
                    child: const Text('Transcribir'),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildAiWorkbench(
    BuildContext context,
    HilvaColors c,
    String? url,
  ) {
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Trabajar con IA',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Cada herramienta conserva su propio resultado sin sobrescribir las demás.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Organizar')),
                  ButtonSegment(value: 1, label: Text('Aclarar idea')),
                  ButtonSegment(value: 2, label: Text('Crear prompt')),
                ],
                selected: {aiTab},
                onSelectionChanged: (value) =>
                    setState(() => aiTab = value.first),
              ),
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: LinearProgressIndicator(),
              ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: switch (aiTab) {
                0 => _buildOrganizeTab(context, c, url),
                1 => _buildClarifyTab(context, c),
                _ => _buildPromptTab(context, c),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrganizeTab(BuildContext context, HilvaColors c, String? url) {
    final organized = _organizedText();
    final linkAnalysis = entry.payload['aiLinkAnalysis'] as String?;
    return Column(
      key: const ValueKey('tab-organize'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : () => _runAi('organize'),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
              label: Text(organized == null ? 'Organizar nota' : 'Reorganizar'),
            ),
            if (url != null)
              OutlinedButton.icon(
                onPressed: busy ? null : () => _runAi('link'),
                icon: const Icon(Icons.link_rounded, size: 17),
                label: const Text('Analizar enlace'),
              ),
          ],
        ),
        if (linkAnalysis != null && linkAnalysis.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ResultBox(
            title: 'Análisis del enlace',
            text: linkAnalysis,
            onCopy: () {
              Clipboard.setData(ClipboardData(text: linkAnalysis));
              widget.onMessage('Análisis copiado.');
            },
            onAppend: () {
              body.text = '${body.text.trim()}\n\n$linkAnalysis'.trim();
              save();
            },
          ),
        ],
        if (organized != null && organized.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ResultBox(
            title: 'Nota organizada',
            text: organized,
            onCopy: () {
              Clipboard.setData(ClipboardData(text: organized));
              widget.onMessage('Resumen copiado.');
            },
            onAppend: () {
              body.text = '${body.text.trim()}\n\n$organized'.trim();
              save();
            },
          ),
        ],
      ],
    );
  }

  Widget _buildClarifyTab(BuildContext context, HilvaColors c) {
    final questions = _questionsText();
    final history = List<Map<String, dynamic>>.from(
      (entry.payload['clarificationHistory'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    return Column(
      key: const ValueKey('tab-clarify'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: busy ? null : () => _runAi('questions'),
          icon: const Icon(Icons.help_outline_rounded, size: 17),
          label: Text(
            questions == null ? 'Generar preguntas' : 'Nuevas preguntas',
          ),
        ),
        if (questions != null && questions.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(questions),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: clarifyDraft,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Tus respuestas',
            hintText:
                'Responde las preguntas aquí para complementar tu nota original…',
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : () => _runAi('integrate_answers'),
              icon: const Icon(Icons.merge_type_rounded, size: 17),
              label: const Text('Integrar respuestas con IA'),
            ),
            OutlinedButton(
              onPressed: busy ? null : _appendAnswersWithoutAi,
              child: const Text('Añadir a la nota'),
            ),
          ],
        ),
        if (history.isNotEmpty) ...[
          const SizedBox(height: 12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Rondas anteriores (${history.length})',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            children: [
              for (final round in history.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SelectableText(
                      '${round['questions'] ?? ''}\n\nRespuestas:\n${round['answers'] ?? ''}'
                          .trim(),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildPromptTab(BuildContext context, HilvaColors c) {
    return Column(
      key: const ValueKey('tab-prompt'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          onPressed: busy ? null : () => _runAi('prompt'),
          icon: const Icon(Icons.terminal_rounded, size: 17),
          label: Text(
            prompt.text.trim().isEmpty
                ? 'Generar prompt'
                : 'Regenerar prompt',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: prompt,
          minLines: 4,
          maxLines: 14,
          decoration: const InputDecoration(
            labelText: 'Prompt editable',
            hintText: 'Tu próximo paso, listo para llevar al PC.',
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () async {
            await save();
            await Clipboard.setData(ClipboardData(text: prompt.text));
            if (context.mounted) {
              widget.onMessage('Prompt copiado.');
            }
          },
          icon: const Icon(Icons.copy_outlined, size: 18),
          label: const Text('Copiar prompt'),
        ),
      ],
    );
  }
}

class _ResultBox extends StatelessWidget {
  final String title;
  final String text;
  final VoidCallback onCopy;
  final VoidCallback onAppend;

  const _ResultBox({
    required this.title,
    required this.text,
    required this.onCopy,
    required this.onAppend,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          SelectableText(text),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: onAppend,
                icon: const Icon(Icons.playlist_add_rounded, size: 17),
                label: const Text('Añadir a mi nota'),
              ),
              TextButton.icon(
                onPressed: onCopy,
                icon: const Icon(Icons.copy_outlined, size: 16),
                label: const Text('Copiar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
