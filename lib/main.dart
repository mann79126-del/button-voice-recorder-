import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';

import 'bvr_model.dart';
import 'bvr_service.dart';

void main() {
  runApp(const VoiceRecorderApp());
}

class VoiceRecorderApp extends StatelessWidget {
  const VoiceRecorderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BVR Recorder',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const RecorderScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class RecorderScreen extends StatefulWidget {
  const RecorderScreen({super.key});

  @override
  State<RecorderScreen> createState() => _RecorderScreenState();
}

enum HardwareShortcutState {
  idle,
  bothHeld,
  upReleasedWaitingClick,
  downReleasedWaitingClick,
}

class _RecorderScreenState extends State<RecorderScreen> {
  late final AudioRecorder _audioRecorder;
  late final AudioPlayer _audioPlayer;
  final BVRService _bvrService = BVRService();

  List<BVR> _recordings = [];
  bool _isLoading = true;

  bool _isRecording = false;
  bool _isShortcutStarted = false; // If started via hardware buttons
  String? _currentPlayingId;
  
  int _recordDuration = 0;
  Timer? _timer;

  HardwareShortcutState _shortcutState = HardwareShortcutState.idle;

  @override
  void initState() {
    super.initState();
    _audioRecorder = AudioRecorder();
    _audioPlayer = AudioPlayer();

    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          if (state == PlayerState.completed || state == PlayerState.stopped) {
            _currentPlayingId = null;
          }
        });
      }
    });

    _loadData();
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  bool _handleHardwareKey(KeyEvent event) {
    final isVolUp = HardwareKeyboard.instance.logicalKeysPressed.contains(LogicalKeyboardKey.audioVolumeUp);
    final isVolDown = HardwareKeyboard.instance.logicalKeysPressed.contains(LogicalKeyboardKey.audioVolumeDown);

    if (_shortcutState == HardwareShortcutState.idle) {
      if (isVolUp && isVolDown) {
        _shortcutState = HardwareShortcutState.bothHeld;
      }
    } else if (_shortcutState == HardwareShortcutState.bothHeld) {
      if (!isVolUp && isVolDown) {
        _shortcutState = HardwareShortcutState.upReleasedWaitingClick;
      } else if (isVolUp && !isVolDown) {
        _shortcutState = HardwareShortcutState.downReleasedWaitingClick;
      } else if (!isVolUp && !isVolDown) {
        _shortcutState = HardwareShortcutState.idle;
      }
    } else if (_shortcutState == HardwareShortcutState.upReleasedWaitingClick) {
      if (isVolUp) {
        _startRecording(fromShortcut: true);
        _shortcutState = HardwareShortcutState.idle;
      } else if (!isVolDown) {
        _shortcutState = HardwareShortcutState.idle;
      }
    } else if (_shortcutState == HardwareShortcutState.downReleasedWaitingClick) {
      if (isVolDown) {
        _stopRecording();
        _shortcutState = HardwareShortcutState.idle;
      } else if (!isVolUp) {
        _shortcutState = HardwareShortcutState.idle;
      }
    }

    return false;
  }

  Future<void> _loadData() async {
    final entries = await _bvrService.loadEntries();
    if (mounted) {
      setState(() {
        _recordings = entries;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _timer?.cancel();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _startRecording({bool fromShortcut = false}) async {
    if (_isRecording) return;

    try {
      if (await _audioRecorder.hasPermission()) {
        final folderPath = await _bvrService.getRecordingsPath();
        final filename = 'audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
        final filePath = p.join(folderPath, filename);

        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
            bitRate: 128000,
            sampleRate: 44100,
          ),
          path: filePath,
        );

        setState(() {
          _isRecording = true;
          _isShortcutStarted = fromShortcut;
          _recordDuration = 0;
        });

        _startTimer();
      }
    } catch (e) {
      debugPrint('Error starting record: $e');
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;

    try {
      final path = await _audioRecorder.stop();
      _timer?.cancel();

      setState(() {
        _isRecording = false;
        _isShortcutStarted = false;
      });

      if (path != null) {
        final location = await _bvrService.getCurrentLocation();
        final colorValue = Colors.primaries[Random().nextInt(Colors.primaries.length)].value;

        final newBvr = BVR(
          id: const Uuid().v4(),
          content: path,
          date: DateTime.now(),
          color: colorValue,
          location: location ?? 'Unknown Location',
        );

        await _bvrService.addEntry(newBvr);
        _loadData();
      }
    } catch (e) {
      debugPrint('Error stopping record: $e');
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      setState(() => _recordDuration++);
    });
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  Future<void> _playRecording(BVR bvr) async {
    if (_currentPlayingId == bvr.id) {
      await _audioPlayer.pause();
      setState(() => _currentPlayingId = null);
    } else {
      await _audioPlayer.play(DeviceFileSource(bvr.content));
      setState(() => _currentPlayingId = bvr.id);
    }
  }

  Future<void> _deleteRecording(BVR bvr) async {
    if (_currentPlayingId == bvr.id) {
      await _audioPlayer.stop();
      setState(() => _currentPlayingId = null);
    }
    await _bvrService.deleteEntry(bvr.id);
    final file = File(bvr.content);
    if (await file.exists()) {
      await file.delete();
    }
    _loadData();
  }

  Widget _buildStep(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 22, color: Colors.white),
          ),
          const SizedBox(width: 14),
          Text(text, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(Icons.mic_none, size: 80, color: Colors.white.withOpacity(0.3)),
            const SizedBox(height: 16),
            const Text(
              'No recordings found.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Hardware Shortcuts',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: 1.2),
                  ),
                  const SizedBox(height: 24),
                  const Text('Start Recording:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                  const SizedBox(height: 12),
                  _buildStep(Icons.pan_tool, '1. Hold BOTH Vol Buttons'),
                  _buildStep(Icons.front_hand, '2. Release Volume UP'),
                  _buildStep(Icons.touch_app, '3. Click Volume UP again'),
                  const Divider(height: 48, color: Colors.white24),
                  const Text('Stop Recording:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.deepPurpleAccent)),
                  const SizedBox(height: 12),
                  _buildStep(Icons.pan_tool, '1. Hold BOTH Vol Buttons'),
                  _buildStep(Icons.back_hand, '2. Release Volume DOWN'),
                  _buildStep(Icons.touch_app, '3. Click Volume DOWN again'),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('BVR Grid'),
            if (_isShortcutStarted) ...[
              const SizedBox(width: 8),
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
              ),
            ]
          ],
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Only show the recording bar if NOT started via shortcut
              if (_isRecording && !_isShortcutStarted)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.redAccent.withOpacity(0.2),
                  child: Column(
                    children: [
                      const Text('Recording...', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                      Text(_formatDuration(_recordDuration), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              
              Expanded(
                child: _isLoading 
                  ? const Center(child: CircularProgressIndicator())
                  : _recordings.isEmpty 
                      ? _buildEmptyState()
                      : GridView.builder(
                          padding: const EdgeInsets.all(16),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                            childAspectRatio: 0.8,
                          ),
                          itemCount: _recordings.length,
                          itemBuilder: (context, index) {
                            final bvr = _recordings[index];
                            final isPlaying = _currentPlayingId == bvr.id;

                            return Container(
                              decoration: BoxDecoration(
                                color: Color(bvr.color).withOpacity(0.3),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Color(bvr.color), width: 2),
                              ),
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    DateFormat('MMM d, yyyy').format(bvr.date),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  Text(
                                    DateFormat('h:mm a').format(bvr.date),
                                    style: const TextStyle(fontSize: 14, color: Colors.white70),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const Icon(Icons.location_on, size: 14, color: Colors.white70),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          bvr.location ?? 'Unknown',
                                          style: const TextStyle(fontSize: 12, color: Colors.white70),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(
                                        icon: Icon(isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled),
                                        color: Colors.white,
                                        iconSize: 32,
                                        onPressed: () => _playRecording(bvr),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete),
                                        color: Colors.redAccent,
                                        onPressed: () => _deleteRecording(bvr),
                                      ),
                                    ],
                                  )
                                ],
                              ),
                            );
                          },
                        ),
              ),
            ],
          ),
          // "Little dot" in top right when recording via shortcut
          if (_isShortcutStarted)
            Positioned(
              top: 10,
              right: 10,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withOpacity(0.5),
                      blurRadius: 8,
                      spreadRadius: 2,
                    )
                  ],
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isRecording ? _stopRecording : () => _startRecording(fromShortcut: false),
        backgroundColor: _isRecording ? Colors.red : Colors.deepPurple,
        child: Icon(_isRecording ? Icons.stop : Icons.mic),
      ),
    );
  }
}
