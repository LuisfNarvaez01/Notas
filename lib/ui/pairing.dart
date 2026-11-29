import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/lan_service.dart';
import 'theme.dart';

class PairingPanel extends StatefulWidget {
  final LanService lan;
  const PairingPanel({super.key, required this.lan});
  @override
  State<PairingPanel> createState() => _PairingPanelState();
}

class _PairingPanelState extends State<PairingPanel> {
  final code = TextEditingController();
  String? qr, error, selectedHost;
  List<String> hosts = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _loadHosts();
  }

  Future<void> _loadHosts() async {
    try {
      final list = await widget.lan.availableHosts();
      if (mounted && list.isNotEmpty) {
        setState(() {
          hosts = list;
          selectedHost ??= list.first;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> action(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo conectar. Comprueba que ambos equipos estén en la misma red y genera un nuevo QR.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> scan() async {
    final result = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScanPage()),
    );
    if (result != null) {
      code.text = result;
      await action(() => widget.lan.pair(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.hilva;
    return ListenableBuilder(
      listenable: widget.lan,
      builder: (context, _) => Container(
        margin: const EdgeInsets.only(top: 24),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tus dispositivos',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: widget.lan.paired
                        ? c.successContainer
                        : c.surfaceAlt,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    widget.lan.status,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: widget.lan.paired
                          ? c.success
                          : c.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Abre Hilva en ambos equipos y conéctalos a la misma red. Genera el QR en el PC y escanéalo desde el celular. Sin cuentas.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (hosts.length > 1) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: hosts.contains(selectedHost)
                    ? selectedHost
                    : hosts.first,
                decoration: const InputDecoration(
                  labelText: 'Interfaz de red local',
                ),
                items: hosts
                    .map((ip) => DropdownMenuItem(value: ip, child: Text(ip)))
                    .toList(),
                onChanged: (v) => setState(() => selectedHost = v),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => action(() async {
                          final value = await widget.lan.pairingCode(
                            host: selectedHost,
                          );
                          if (mounted) setState(() => qr = value);
                        }),
                  icon: const Icon(Icons.qr_code),
                  label: const Text('Mostrar QR'),
                ),
                if (Platform.isAndroid)
                  OutlinedButton.icon(
                    onPressed: busy ? null : scan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Escanear QR'),
                  ),
                if (widget.lan.paired)
                  OutlinedButton(
                    onPressed: busy ? null : () => action(widget.lan.sync),
                    child: const Text('Sincronizar ahora'),
                  ),
                if (widget.lan.paired)
                  TextButton(
                    onPressed: busy ? null : () => action(widget.lan.forget),
                    child: const Text('Desvincular'),
                  ),
              ],
            ),
            if (qr != null) ...[
              const SizedBox(height: 14),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: QrImageView(
                  data: qr!,
                  size: 220,
                  backgroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Válido 5 minutos. El código permite vincular un dispositivo.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton.icon(
                onPressed: () => Clipboard.setData(ClipboardData(text: qr!)),
                icon: const Icon(Icons.copy, size: 17),
                label: const Text('Copiar código'),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: code,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'O pega el código del otro equipo',
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: busy
                  ? null
                  : () => action(() => widget.lan.pair(code.text.trim())),
              child: const Text('Vincular con código'),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Sincronización automática cada 5 minutos con Hilva abierta; en Windows también desde la bandeja. Máximo 45 MB de adjuntos por intercambio.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Escanear QR de Hilva')),
    body: MobileScanner(
      onDetect: (capture) {
        final value = capture.barcodes.firstOrNull?.rawValue;
        if (!done && value != null) {
          done = true;
          Navigator.pop(context, value);
        }
      },
    ),
  );
}
