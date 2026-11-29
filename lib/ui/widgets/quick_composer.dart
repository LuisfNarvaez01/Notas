import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../data/store.dart';
import '../../services/link_service.dart';
import '../theme.dart';

class QuickComposer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final List<Entry> projects;
  final String? selectedProjectId;
  final ValueChanged<String?> onProjectChanged;
  final List<String> attachments;
  final bool recording;
  final bool expanded;
  final ValueChanged<bool> onExpandChanged;
  final VoidCallback onToggleRecord;
  final VoidCallback onAttachImage;
  final ValueChanged<String> onRemoveAttachment;
  final VoidCallback onSave;
  final VoidCallback onPasteLink;
  final String? clipboardUrl;

  const QuickComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.projects,
    required this.selectedProjectId,
    required this.onProjectChanged,
    required this.attachments,
    required this.recording,
    required this.expanded,
    required this.onExpandChanged,
    required this.onToggleRecord,
    required this.onAttachImage,
    required this.onRemoveAttachment,
    required this.onSave,
    required this.onPasteLink,
    this.clipboardUrl,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    final hasContent =
        controller.text.trim().isNotEmpty || attachments.isNotEmpty || recording;
    final isOpen = expanded || hasContent;
    final safeProjectId = projects.any((p) => p.id == selectedProjectId)
        ? selectedProjectId
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isOpen ? c.primary.withValues(alpha: .45) : c.border,
          ),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: isOpen
              ? _buildExpanded(context, c, safeProjectId)
              : _buildCollapsed(context, c),
        ),
      ),
    );
  }

  Widget _buildCollapsed(BuildContext context, HilvaColors c) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        onExpandChanged(true);
        focusNode.requestFocus();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: c.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.add_rounded, size: 19, color: c.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '¿Qué se te ocurrió?',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: c.onSurfaceVariant,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Grabar voz',
              onPressed: () {
                onExpandChanged(true);
                onToggleRecord();
              },
              icon: const Icon(Icons.mic_none_rounded, size: 20),
            ),
            IconButton(
              tooltip: 'Adjuntar imagen',
              onPressed: () {
                onExpandChanged(true);
                onAttachImage();
              },
              icon: const Icon(Icons.image_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Pegar enlace del portapapeles',
              onPressed: onPasteLink,
              icon: const Icon(Icons.link_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpanded(
    BuildContext context,
    HilvaColors c,
    String? safeProjectId,
  ) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): onSave,
        const SingleActivator(LogicalKeyboardKey.escape): () {
          focusNode.unfocus();
          onExpandChanged(false);
        },
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (clipboardUrl != null && controller.text.trim().isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ActionChip(
                  avatar: Icon(
                    LinkService.detectPlatform(clipboardUrl!).icon,
                    size: 16,
                    color: c.primary,
                  ),
                  label: Text(
                    'Pegar enlace de ${LinkService.detectPlatform(clipboardUrl!).label}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: onPasteLink,
                ),
              ),
            TextField(
              controller: controller,
              focusNode: focusNode,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Escribe una idea, pega un enlace o graba una nota…',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            if (recording) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.graphic_eq_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Grabando audio…',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: onToggleRecord,
                      child: const Text('Detener'),
                    ),
                  ],
                ),
              ),
            ],
            if (attachments.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: attachments
                    .map(
                      (a) => InputChip(
                        avatar: Icon(
                          p.extension(a) == '.m4a'
                              ? Icons.graphic_eq_rounded
                              : Icons.image_outlined,
                          size: 16,
                        ),
                        label: Text(
                          p.extension(a) == '.m4a' ? 'Audio' : 'Imagen',
                        ),
                        onDeleted: () => onRemoveAttachment(a),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton(
                  tooltip: recording ? 'Detener grabación' : 'Grabar voz',
                  onPressed: onToggleRecord,
                  icon: Icon(
                    recording ? Icons.stop_circle : Icons.mic_none_rounded,
                    color: recording
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
                IconButton(
                  tooltip: 'Adjuntar imagen',
                  onPressed: onAttachImage,
                  icon: const Icon(Icons.image_outlined),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: c.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: safeProjectId,
                        isExpanded: true,
                        isDense: true,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: c.onSurface,
                          fontFamily: 'Manrope',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Sin proyecto'),
                          ),
                          ...projects.map(
                            (e) => DropdownMenuItem<String?>(
                              value: e.id,
                              child: Text(
                                e.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: onProjectChanged,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                if (controller.text.trim().isEmpty &&
                    attachments.isEmpty &&
                    !recording)
                  TextButton(
                    onPressed: () {
                      focusNode.unfocus();
                      onExpandChanged(false);
                    },
                    child: const Text('Cerrar'),
                  ),
                FilledButton(
                  onPressed: recording ? null : onSave,
                  child: const Text('Guardar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
