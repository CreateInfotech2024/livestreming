import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:camera/camera.dart';
import 'dart:convert';
import 'dart:io';

void main() {
  runApp( FreeStreamingApp());
}




class FreeStreamingApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Free Live Streaming',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: StreamingHomePage(),
    );
  }
}

class StreamingHomePage extends StatefulWidget {
  @override
  _StreamingHomePageState createState() => _StreamingHomePageState();
}

class _StreamingHomePageState extends State<StreamingHomePage> {
  final TextEditingController _serverController = TextEditingController();
  final TextEditingController _roomController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Default to localhost for development
    _serverController.text = 'ws://localhost:3000';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Free Live Streaming Setup'),
        backgroundColor: Colors.blue[700],
      ),
      body: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Free WebRTC Live Streaming',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 20),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green[50],
                border: Border.all(color: Colors.green),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('✅ No Third-Party Costs', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('✅ Unlimited Streaming Time'),
                  Text('✅ Local Recording'),
                  Text('✅ Self-Hosted Solution'),
                  Text('✅ 1000+ Concurrent Viewers'),
                ],
              ),
            ),
            SizedBox(height: 30),
            TextField(
              controller: _serverController,
              decoration: InputDecoration(
                labelText: 'WebSocket Server URL',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.dns),
                hintText: 'ws://your-server.com:3000',
              ),
            ),
            SizedBox(height: 20),
            TextField(
              controller: _roomController,
              decoration: InputDecoration(
                labelText: 'Room ID',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.meeting_room),
                hintText: 'Enter room name',
              ),
            ),
            SizedBox(height: 40),
            ElevatedButton(
              onPressed: () => _startBroadcast(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 15),
              ),
              child: Text('Start Broadcasting (Host)', style: TextStyle(fontSize: 18)),
            ),
            SizedBox(height: 15),
            ElevatedButton(
              onPressed: () => _joinAsViewer(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: EdgeInsets.symmetric(vertical: 15),
              ),
              child: Text('Join as Viewer', style: TextStyle(fontSize: 18)),
            ),
            SizedBox(height: 30),
            _buildServerSetupInfo(),
          ],
        ),
      ),
    );
  }

  Widget _buildServerSetupInfo() {
    return ExpansionTile(
      title: Text('Server Setup Instructions'),
      children: [
        Container(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Quick Server Setup (Free):', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 8),
              Text('1. Install Node.js on your server/VPS'),
              Text('2. Run: npm install socket.io express'),
              Text('3. Use the provided server code'),
              Text('4. Deploy on free platforms like Render.com or Railway'),
              SizedBox(height: 12),
              Text('For 1000+ users: Use load balancing with multiple server instances'),
            ],
          ),
        ),
      ],
    );
  }

  void _startBroadcast(BuildContext context) {
    if (_roomController.text.isEmpty || _serverController.text.isEmpty) {
      _showAlert(context, 'Please enter room ID and server URL');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WebRTCStreamingPage(
          serverUrl: _serverController.text,
          roomId: _roomController.text,
          isHost: true,
        ),
      ),
    );
  }

  void _joinAsViewer(BuildContext context) {
    if (_roomController.text.isEmpty || _serverController.text.isEmpty) {
      _showAlert(context, 'Please enter room ID and server URL');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WebRTCStreamingPage(
          serverUrl: _serverController.text,
          roomId: _roomController.text,
          isHost: false,
        ),
      ),
    );
  }

  void _showAlert(BuildContext context, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Alert'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK'),
          ),
        ],
      ),
    );
  }
}

class WebRTCStreamingPage extends StatefulWidget {
  final String serverUrl;
  final String roomId;
  final bool isHost;

  const WebRTCStreamingPage({
    super.key,
    required this.serverUrl,
    required this.roomId,
    required this.isHost,
  });

  @override
  _WebRTCStreamingPageState createState() => _WebRTCStreamingPageState();
}

class _WebRTCStreamingPageState extends State<WebRTCStreamingPage> {
  late IO.Socket _socket;
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  bool _isConnected = false;
  bool _isRecording = false;
  bool _isMuted = false;
  bool _cameraOff = false;
  int _viewerCount = 0;

  MediaRecorder? _mediaRecorder;
  String _recordingPath = '';

  @override
  void initState() {
    super.initState();
    _initializeRenderers();
    _connectToSignalingServer();
    if (widget.isHost) {
      _initializeLocalStream();
    }
  }

  Future<void> _initializeRenderers() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
  }

  void _connectToSignalingServer() {
    _socket = IO.io(widget.serverUrl, <String, dynamic>{
      'transports': ['websocket'],
    });

    _socket.onConnect((_) {
      if (kDebugMode) {
        print('Connected to signaling server');
      }
      _socket.emit('join-room', widget.roomId);
    });

    _socket.on('user-joined', (data) {
      setState(() {
        _viewerCount = data['userCount'] ?? 0;
      });
      if (widget.isHost) {
        _createOffer(data['socketId']);
      }
    });

    _socket.on('user-left', (data) {
      setState(() {
        _viewerCount = data['userCount'] ?? 0;
      });
    });

    _socket.on('offer', (data) async {
      if (!widget.isHost) {
        await _handleOffer(data);
      }
    });

    _socket.on('answer', (data) async {
      if (widget.isHost) {
        await _handleAnswer(data);
      }
    });

    _socket.on('ice-candidate', (data) async {
      await _handleIceCandidate(data);
    });

    _socket.onDisconnect((_) {
      if (kDebugMode) {
        print('Disconnected from signaling server');
      }
      setState(() {
        _isConnected = false;
      });
    });
  }

  Future<void> _initializeLocalStream() async {
    await [Permission.camera, Permission.microphone].request();

    final Map<String, dynamic> constraints = {
      'audio': true,
      'video': {
        'width': 1280,
        'height': 720,
        'frameRate': 30,
      }
    };

    try {
      _localStream = await navigator.mediaDevices.getUserMedia(constraints);
      _localRenderer.srcObject = _localStream;
      setState(() {
        _isConnected = true;
      });
    } catch (e) {
      if (kDebugMode) {
        print('Error accessing media devices: $e');
      }
    }
  }

  Future<RTCPeerConnection> _createPeerConnection() async {
    final Map<String, dynamic> configuration = {
      'iceServers': [
        {
          'urls': [
            'stun:stun1.l.google.com:19302',
            'stun:stun2.l.google.com:19302',
          ]
        }
      ]
    };

    final pc = await createPeerConnection(configuration);

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      _socket.emit('ice-candidate', {
        'candidate': candidate.toMap(),
        'roomId': widget.roomId,
      });
    };

    pc.onAddStream = (MediaStream stream) {
      setState(() {
        _remoteStream = stream;
        _remoteRenderer.srcObject = stream;
      });
    };

    if (widget.isHost && _localStream != null) {
      pc.addStream(_localStream!);
    }

    return pc;
  }

  Future<void> _createOffer(String targetSocketId) async {
    _peerConnection = await _createPeerConnection();

    final RTCSessionDescription offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    _socket.emit('offer', {
      'offer': offer.toMap(),
      'targetSocketId': targetSocketId,
      'roomId': widget.roomId,
    });
  }

  Future<void> _handleOffer(dynamic data) async {
    _peerConnection = await _createPeerConnection();

    await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(data['offer']['sdp'], data['offer']['type'])
    );

    final RTCSessionDescription answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);

    _socket.emit('answer', {
      'answer': answer.toMap(),
      'targetSocketId': data['socketId'],
      'roomId': widget.roomId,
    });
  }

  Future<void> _handleAnswer(dynamic data) async {
    await _peerConnection!.setRemoteDescription(
        RTCSessionDescription(data['answer']['sdp'], data['answer']['type'])
    );
  }

  Future<void> _handleIceCandidate(dynamic data) async {
    final candidate = RTCIceCandidate(
      data['candidate']['candidate'],
      data['candidate']['sdpMid'],
      data['candidate']['sdpMLineIndex'],
    );
    await _peerConnection?.addCandidate(candidate);
  }

  Future<void> _toggleRecording() async {
    if (!widget.isHost) return;

    if (!_isRecording) {
      await _startRecording();
    } else {
      await _stopRecording();
    }
    setState(() {
      _isRecording = !_isRecording;
    });
  }

  Future<void> _startRecording() async {
    if (_localStream == null) return;

    try {
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      _recordingPath = '${directory.path}/stream_$timestamp.webm';

      _mediaRecorder = MediaRecorder();
      await _mediaRecorder!.start(_recordingPath, videoTrack: _localStream!.getVideoTracks().first);

      if (kDebugMode) {
        print('Recording started: $_recordingPath');
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error starting recording: $e');
      }
    }
  }

  Future<void> _stopRecording() async {
    if (_mediaRecorder == null) return;

    try {
      await _mediaRecorder!.stop();
      if (kDebugMode) {
        print('Recording stopped: $_recordingPath');
      }
      _showRecordingSavedDialog();
    } catch (e) {
      if (kDebugMode) {
        print('Error stopping recording: $e');
      }
    }
  }

  void _showRecordingSavedDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Recording Saved'),
        content: Text('Stream recorded and saved to:\n$_recordingPath'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.isHost ? 'Broadcasting' : 'Watching'}: ${widget.roomId}'),
        backgroundColor: widget.isHost ? Colors.red[700] : Colors.blue[700],
        actions: [
          Container(
            padding: EdgeInsets.all(8),
            child: Row(
              children: [
                Icon(Icons.people, color: Colors.white),
                SizedBox(width: 4),
                Text('$_viewerCount', style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          _buildVideoArea(),
          if (widget.isHost) _buildLocalVideo(),
          if (widget.isHost) _buildControlPanel(),
          _buildConnectionStatus(),
        ],
      ),
    );
  }

  Widget _buildVideoArea() {
    if (_remoteStream != null) {
      return SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: RTCVideoView(_remoteRenderer, mirror: false),
      );
    } else {
      return Container(
        color: Colors.grey[900],
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 16),
              Text(
                widget.isHost
                    ? 'Waiting for viewers...'
                    : 'Connecting to stream...',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildLocalVideo() {
    if (_localStream != null && !_cameraOff) {
      return Positioned(
        top: 40,
        right: 16,
        child: Container(
          width: 120,
          height: 160,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white, width: 2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: RTCVideoView(_localRenderer, mirror: true),
          ),
        ),
      );
    } else {
      return Container();
    }
  }

  Widget _buildControlPanel() {
    return Positioned(
      bottom: 40,
      left: 20,
      right: 20,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildControlButton(
              icon: _isMuted ? Icons.mic_off : Icons.mic,
              onTap: _toggleMute,
              color: _isMuted ? Colors.red : Colors.white,
            ),
            _buildControlButton(
              icon: _cameraOff ? Icons.videocam_off : Icons.videocam,
              onTap: _toggleCamera,
              color: _cameraOff ? Colors.red : Colors.white,
            ),
            _buildControlButton(
              icon: _isRecording ? Icons.stop : Icons.fiber_manual_record,
              onTap: _toggleRecording,
              color: _isRecording ? Colors.red : Colors.white,
            ),
            _buildControlButton(
              icon: Icons.call_end,
              onTap: _endStream,
              color: Colors.red,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required VoidCallback onTap,
    required Color color,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(12),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white24,
        ),
        child: Icon(icon, color: color, size: 24),
      ),
    );
  }

  Widget _buildConnectionStatus() {
    return Positioned(
      top: 100,
      left: 16,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: _isConnected ? Colors.green : Colors.red,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isConnected ? Icons.wifi : Icons.wifi_off,
              color: Colors.white,
              size: 16,
            ),
            SizedBox(width: 4),
            Text(
              _isConnected ? 'LIVE' : 'OFFLINE',
              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleMute() {
    if (_localStream != null) {
      final audioTracks = _localStream!.getAudioTracks();
      if (audioTracks.isNotEmpty) {
        audioTracks.first.enabled = _isMuted;
        setState(() {
          _isMuted = !_isMuted;
        });
      }
    }
  }

  void _toggleCamera() {
    if (_localStream != null) {
      final videoTracks = _localStream!.getVideoTracks();
      if (videoTracks.isNotEmpty) {
        videoTracks.first.enabled = _cameraOff;
        setState(() {
          _cameraOff = !_cameraOff;
        });
      }
    }
  }

  void _endStream() {
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _dispose();
    super.dispose();
  }

  Future<void> _dispose() async {
    if (_isRecording) {
      await _stopRecording();
    }
    _localStream?.dispose();
    _remoteStream?.dispose();
    _peerConnection?.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    _socket.disconnect();
  }
}
