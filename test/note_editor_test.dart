import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hilva/data/store.dart';
import 'package:hilva/services/ai_service.dart';
import 'package:hilva/ui/theme.dart';
import 'package:hilva/ui/widgets/note_editor.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'Organizar, Aclarar idea (con respuestas) y Crear prompt no se sobrescriben entre sí y preservan original',
    (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async => call.method == 'read' ? 'gsk_test_key' : null,
      );

      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('hilva-editor-test'),
      ))!;
      final store = (await tester.runAsync(
        () => Store.open(directory: dir.path),
      ))!;

      final entry = (await tester.runAsync(
        () => store.save('note', {
          'title': 'Idea inicial',
          'body': 'Agregar botón de exportar en el historial',
          'original': 'Agregar botón de exportar en el historial',
          'projectId': 'missing-project-id',
          'status': 'Capturada',
          'tags': <String>[],
          'attachments': <String>[],
        }),
      ))!;

      var callIndex = 0;
      final responses = [
        'Resumen organizado de prueba',
        '1. ¿En qué formato exporta?\n2. ¿Incluye filtros?',
        'Agregar botón de exportar a CSV respetando los filtros activos',
        'Prompt final listo para implementar CSV',
      ];

      tester.view.physicalSize = const Size(500, 1000);
      tester.view.devicePixelRatio = 1;

      final messages = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: hilvaTheme(false),
          home: Scaffold(
            body: NoteEditor(
              entry: entry,
              store: store,
              onMessage: messages.add,
              aiFactory: () => AiService(
                client: MockClient((req) async {
                  final text = responses[callIndex++];
                  return http.Response(
                    jsonEncode({
                      'choices': [
                        {
                          'message': {'content': text},
                        },
                      ],
                    }),
                    200,
                    headers: {'content-type': 'application/json; charset=utf-8'},
                  );
                }),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> waitForAsync(bool Function() condition, String label) async {
        for (var i = 0; i < 60; i++) {
          await tester.pump();
          if (condition() &&
              find.byType(LinearProgressIndicator).evaluate().isEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
        await tester.pump();
        expect(
          condition(),
          isTrue,
          reason:
              'Timed out waiting for $label. messages=$messages payload=${store.find(entry.id)?.payload}',
        );
        expect(
          find.byType(LinearProgressIndicator),
          findsNothing,
          reason: 'Still busy after $label. messages=$messages',
        );
        await tester.pumpAndSettle();
      }

      // 1. Organizar
      await tester.ensureVisible(find.text('Organizar nota'));
      await tester.tap(find.text('Organizar nota'));
      await waitForAsync(
        () => store.find(entry.id)?.payload['aiOrganized'] != null || messages.isNotEmpty,
        'organize',
      );
      expect(messages, isEmpty);
      expect(find.text('Resumen organizado de prueba', findRichText: true), findsOneWidget);

      // 2. Aclarar idea -> Generar preguntas -> Responder -> Integrar respuestas con IA
      await tester.ensureVisible(find.text('Aclarar idea'));
      await tester.tap(find.text('Aclarar idea'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Generar preguntas'));
      await tester.tap(find.text('Generar preguntas'));
      await waitForAsync(
        () => store.find(entry.id)?.payload['aiQuestions'] != null || messages.isNotEmpty,
        'questions',
      );
      expect(messages, isEmpty);
      expect(
        find.textContaining('¿En qué formato exporta?', findRichText: true),
        findsOneWidget,
      );

      await tester.ensureVisible(find.widgetWithText(TextField, 'Tus respuestas'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Tus respuestas'),
        '1. CSV. 2. Sí, solo notas visibles.',
      );
      await tester.ensureVisible(find.text('Integrar respuestas con IA'));
      await tester.tap(find.text('Integrar respuestas con IA'));
      await waitForAsync(
        () => (store.find(entry.id)?.payload['clarificationHistory'] as List?)?.isNotEmpty == true,
        'integrate',
      );
      expect(messages, ['Respuestas integradas a tu nota.']);
      messages.clear();

      // 3. Crear prompt sin borrar Organizar ni Aclarar
      await tester.ensureVisible(find.text('Crear prompt'));
      await tester.tap(find.text('Crear prompt'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Generar prompt'));
      await tester.tap(find.text('Generar prompt'));
      await waitForAsync(
        () => (store.find(entry.id)?.payload['prompt'] as String?)?.isNotEmpty == true || messages.isNotEmpty,
        'prompt',
      );
      expect(messages, isEmpty);
      await tester.ensureVisible(
        find.widgetWithText(TextField, 'Prompt editable'),
      );
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(TextField, 'Prompt editable'),
            )
            .controller
            ?.text,
        'Prompt final listo para implementar CSV',
      );

      final updated = store.find(entry.id)!;
      expect(updated.payload['original'], 'Agregar botón de exportar en el historial');
      expect(updated.body, 'Agregar botón de exportar a CSV respetando los filtros activos');
      expect(updated.payload['aiOrganized'], 'Resumen organizado de prueba');
      expect(updated.payload['aiQuestions'], contains('¿En qué formato exporta?'));
      expect((updated.payload['clarificationHistory'] as List).length, 1);
      expect(updated.payload['prompt'], 'Prompt final listo para implementar CSV');

      // 4. Al editar una URL en el cuerpo y desmontar, se actualiza isLink y se guarda snapshot en dispose()
      await tester.enterText(
        find.widgetWithText(TextField, 'Tu nota'),
        'Revisar https://www.tiktok.com/@dev/video/123',
      );
      await tester.pumpWidget(const SizedBox());
      await waitForAsync(
        () => store.find(entry.id)?.payload['isLink'] == true,
        'dispose save',
      );

      final afterDispose = store.find(entry.id)!;
      expect(afterDispose.payload['isLink'], isTrue);
      expect(
        afterDispose.payload['url'],
        'https://www.tiktok.com/@dev/video/123',
      );

      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await store.close();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      });
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
