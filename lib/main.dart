import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;

const native = MethodChannel('ambient_recorder/recording');

void main() => runApp(const AmbientRecorderApp());

class AmbientRecorderApp extends StatelessWidget {
  const AmbientRecorderApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ambient Recorder',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xff62745b), brightness: Brightness.dark, useMaterial3: true),
    home: const RecorderHome(),
  );
}

class RecorderHome extends StatefulWidget {
  const RecorderHome({super.key});
  @override
  State<RecorderHome> createState() => _RecorderHomeState();
}

class _RecorderHomeState extends State<RecorderHome> {
  int hours = 8;
  bool recording = false;
  String status = 'Ready';
  DateTime? startedAt;
  Timer? ticker;
  Duration elapsed = Duration.zero;
  List<FileSystemEntity> files = [];
  final tokenController = TextEditingController();
  final folderController = TextEditingController(text: 'AmbientRecordings');

  @override
  void initState() {
    super.initState();
    _refreshFiles();
    native.setMethodCallHandler((call) async {
      if (call.method == 'recordingState') {
        if (mounted) setState(() {
          recording = call.arguments == true;
          status = recording ? 'Recording' : 'Stopped';
        });
      }
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    tokenController.dispose();
    folderController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final result = await native.invokeMethod<bool>('startRecording', {'durationHours': hours, 'segmentMinutes': 10});
      if (result == true && mounted) {
        setState(() { recording = true; status = 'Recording — notification active'; startedAt = DateTime.now(); elapsed = Duration.zero; });
        ticker?.cancel();
        ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (startedAt != null && mounted) setState(() => elapsed = DateTime.now().difference(startedAt!));
        });
      }
    } on PlatformException catch (e) {
      _message(e.message ?? 'Unable to start recording');
    }
  }

  Future<void> _stop() async {
    try {
      await native.invokeMethod('stopRecording');
      ticker?.cancel();
      if (mounted) setState(() { recording = false; status = 'Stopped'; startedAt = null; });
      await _refreshFiles();
    } on PlatformException catch (e) { _message(e.message ?? 'Unable to stop'); }
  }

  Future<void> _refreshFiles() async {
    final dir = await getApplicationDocumentsDirectory();
    final list = dir.listSync().where((e) => e.path.endsWith('.m4a')).toList()..sort((a,b) => b.path.compareTo(a.path));
    if (mounted) setState(() => files = list);
  }

  Future<void> _uploadPending() async {
    final token = tokenController.text.trim();
    if (token.isEmpty) { _message('Provide a Microsoft Graph access token. See README for OAuth setup.'); return; }
    final dir = await getApplicationDocumentsDirectory();
    final pending = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.m4a')).toList();
    if (pending.isEmpty) { _message('No local M4A files found.'); return; }
    int success = 0;
    for (final file in pending) {
      try {
        final name = Uri.encodeComponent(file.uri.pathSegments.last);
        final folder = Uri.encodeComponent(folderController.text.trim().isEmpty ? 'AmbientRecordings' : folderController.text.trim());
        final uri = Uri.parse('https://graph.microsoft.com/v1.0/me/drive/special/approot:/$folder/$name:/content');
        final response = await http.put(uri, headers: {'Authorization': 'Bearer $token', 'Content-Type': 'audio/mp4'}, body: await file.readAsBytes());
        if (response.statusCode >= 200 && response.statusCode < 300) success++;
      } catch (_) {}
    }
    _message('Uploaded $success of ${pending.length} files. Local files are retained.');
  }

  void _message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  String _duration(Duration d) => '${d.inHours.toString().padLeft(2,'0')}:${(d.inMinutes%60).toString().padLeft(2,'0')}:${(d.inSeconds%60).toString().padLeft(2,'0')}';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ambient Recorder'), actions: [IconButton(onPressed: _refreshFiles, icon: const Icon(Icons.refresh))]),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Recording session', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 18),
        SegmentedButton<int>(segments: const [ButtonSegment(value: 8,label: Text('8 hours')), ButtonSegment(value: 10,label: Text('10 hours'))], selected: {hours}, onSelectionChanged: recording ? null : (s) => setState(() => hours=s.first)),
        const SizedBox(height: 24),
        Center(child: Icon(recording ? Icons.mic : Icons.mic_none, size: 58, color: recording ? Colors.redAccent : Colors.white70)),
        Center(child: Text(recording ? 'RECORDING' : 'READY', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
        const SizedBox(height: 8),
        Center(child: Text(_duration(elapsed), style: const TextStyle(fontSize: 32, fontFeatures: []))),
        Center(child: Text(status, style: TextStyle(color: Colors.white.withOpacity(.7)))),
        const SizedBox(height: 18),
        SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: recording ? _stop : _start, icon: Icon(recording ? Icons.stop : Icons.fiber_manual_record), label: Text(recording ? 'Stop session' : 'Start ${hours}-hour session'))),
        const SizedBox(height: 8),
        const Text('Recording is user-initiated. Android displays an ongoing microphone notification and privacy indicator.', style: TextStyle(fontSize: 12, color: Colors.white70)),
      ]))),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('OneDrive upload', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(controller: folderController, decoration: const InputDecoration(labelText: 'OneDrive app-folder subfolder')),
        TextField(controller: tokenController, obscureText: true, decoration: const InputDecoration(labelText: 'Microsoft Graph access token (temporary setup)')),
        const SizedBox(height: 8),
        const Text('OAuth sign-in is not wired into this starter build. Use the documented delegated token flow in README; never share or hard-code a token.', style: TextStyle(fontSize: 12, color: Colors.orangeAccent)),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _uploadPending, icon: const Icon(Icons.cloud_upload), label: const Text('Upload local recordings')),
      ]))),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Expanded(child: Text('Local recordings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))), Text('${files.length} files')]),
        const SizedBox(height: 8),
        if (files.isEmpty) const Text('No recordings yet.') else ...files.map((f) => ListTile(dense: true, leading: const Icon(Icons.audio_file), title: Text(f.uri.pathSegments.last), subtitle: Text('${(File(f.path).lengthSync()/1024).toStringAsFixed(0)} KB'))),
      ]))),
    ]),
  );
}
