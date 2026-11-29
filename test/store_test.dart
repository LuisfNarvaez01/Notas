import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hilva/data/store.dart';
import 'package:path/path.dart' as p;

void main() {
  test('version 1 notes receive persistent clocks without changing original', () async {
    final dir=await Directory.systemTemp.createTemp('hilva-upgrade');
    var s=await Store.open(directory:dir.path);
    final entry=await s.save('note',{'title':'Antigua','body':'Texto','original':'Texto'});
    await s.db.update('entries',{'payload':'{"title":"Antigua","body":"Texto","original":"Texto"}'},where:'id=?',whereArgs:[entry.id]);
    await s.close();s=await Store.open(directory:dir.path);
    final clock=s.records.single.payload['_lanClock'];expect(clock,isNotEmpty);expect(s.records.single.payload['original'],'Texto');
    await s.close();s=await Store.open(directory:dir.path);expect(s.records.single.payload['_lanClock'],clock);
    await s.close();await dir.delete(recursive:true);
  });

  test('offline save survives reopening and preserves original', () async {
    final dir = await Directory.systemTemp.createTemp('hilva-test');
    var s = await Store.open(directory: dir.path);
    final n = await s.save('note', {
      'title': 'Cola',
      'body': 'Limpiar cola',
      'original': 'Limpiar cola',
    });
    await s.save('note', {
      ...n.payload,
      'body': 'Vaciar cola completa',
    }, id: n.id);
    await s.close();
    s = await Store.open(directory: dir.path);
    expect(s.records.single.payload['original'], 'Limpiar cola');
    expect(s.records.single.payload['body'], 'Vaciar cola completa');
    expect(s.pending.length, 1);
    await s.close();
    await dir.delete(recursive: true);
  });
  test(
    'sync response cannot overwrite changes made during network request',
    () async {
      final dir = await Directory.systemTemp.createTemp('hilva-test');
      final s = await Store.open(directory: dir.path);
      final n = await s.save('note', {'body': 'first'});
      final sent = s.pending;
      await s.save('note', {'body': 'second'}, id: n.id);
      await s.mergeRemote([
        {...sent.single, 'revision': 1, 'base_revision': 1},
      ], sent);
      expect(s.records.single.payload['body'], 'second');
      expect(s.pending.length, 1);
      await s.close();
      await dir.delete(recursive: true);
    },
  );

  test('removeProject unassigns notes without deleting them', () async {
    final dir = await Directory.systemTemp.createTemp('hilva-proj-del');
    final s = await Store.open(directory: dir.path);
    final proj = await s.save('project', {'title': 'TubeDeck', 'body': 'ctx'});
    final note = await s.save('note', {
      'title': 'Idea',
      'body': 'Algo',
      'projectId': proj.id,
    });
    await s.removeProject(proj.id);
    expect(s.find(proj.id), isNull);
    final updated = s.find(note.id)!;
    expect(updated.projectId, isNull);
    await s.close();
    await dir.delete(recursive: true);
  });

  test('ingestPendingInboxQueue imports queued shares and clears queue files', () async {
    final dir = await Directory.systemTemp.createTemp('hilva-queue');
    final s = await Store.open(directory: dir.path);
    final queueDir = Directory(p.join(dir.path, 'inbox_queue'));
    await queueDir.create(recursive: true);
    final qFile = File(p.join(queueDir.path, '1.json'));
    await qFile.writeAsString(
      jsonEncode({
        'title': 'Video interesante',
        'body': 'https://www.instagram.com/reel/abc/',
        'projectId': '',
        'isLink': true,
        'url': 'https://www.instagram.com/reel/abc/',
        'attachments': [],
      }),
    );
    final count = await s.ingestPendingInboxQueue();
    expect(count, 1);
    expect(await qFile.exists(), isFalse);
    expect(s.records.single.payload['isLink'], isTrue);
    expect(s.records.single.projectId, isNull);
    await s.close();
    await dir.delete(recursive: true);
  });
}
