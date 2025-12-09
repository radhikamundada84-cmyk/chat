// lib/main.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui'; // For BackdropFilter

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_player/video_player.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const DigiYantraChatApp());
}

class DigiYantraChatApp extends StatelessWidget {
  const DigiYantraChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cosmic Jantar Mantar Chatbot',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: false).copyWith(
        primaryColor: Colors.deepPurple,
        scaffoldBackgroundColor: const Color(0xFF180326), // Deep purple-black
        colorScheme: ColorScheme.fromSwatch(
          primarySwatch: Colors.deepPurple,
          brightness: Brightness.dark,
        ).copyWith(
          secondary: Colors.purpleAccent,
        ),
        textTheme: GoogleFonts.rajdhaniTextTheme(
          ThemeData.dark().textTheme,
        ),
      ),
      home: const AppRoot(),
    );
  }
}

/// --------- Mood engine + widget ---------
enum Mood { calm, happy, irritated, thinking }

class MoodEngine {
  // naive keyword-based mood detection — tweak as needed
  static Mood detectMoodFromText(String text) {
    final t = text.toLowerCase();
    final happy = ['good', 'great', 'well', 'wonderful', 'thanks', 'thank', 'awesome', 'nice'];
    final irritated = ['stupid', 'hate', 'angry', 'wrong', 'no', 'stop', 'bad', 'annoy'];
    final thinking = ['how', 'why', 'calculate', 'complex', 'explain', 'think', 'solve', 'example', '?'];

    for (var w in irritated) if (t.contains(w)) return Mood.irritated;
    for (var w in thinking) if (t.contains(w)) return Mood.thinking;
    for (var w in happy) if (t.contains(w)) return Mood.happy;

    return Mood.calm;
  }

  static String assetForMood(Mood m) {
    switch (m) {
      case Mood.happy:
        return 'assets/videos/narada_happy.mp4';
      case Mood.irritated:
        return 'assets/videos/narada_irritated.mp4';
      case Mood.thinking:
        return 'assets/videos/narada_thinking.mp4';
      case Mood.calm:
      default:
        return 'assets/videos/narada_calm.mp4';
    }
  }
}

/// Video avatar widget which crossfades between moods (circle masked)
class MoodVideoAvatar extends StatefulWidget {
  final Mood initialMood;
  final double size;
  final Duration crossFadeDuration;

  const MoodVideoAvatar({
    super.key,
    this.initialMood = Mood.calm,
    this.size = 120,
    this.crossFadeDuration = const Duration(milliseconds: 600),
  });

  @override
  State<MoodVideoAvatar> createState() => _MoodVideoAvatarState();
}

class _MoodVideoAvatarState extends State<MoodVideoAvatar> {
  VideoPlayerController? _controller;
  String? _currentAsset;
  Mood? _mood;

  @override
  void initState() {
    super.initState();
    _mood = widget.initialMood;
    _initForMood(_mood!, autoplay: true);
  }

  Future<void> _initForMood(Mood mood, {bool autoplay = false}) async {
    final asset = MoodEngine.assetForMood(mood);

    if (_currentAsset == asset) {
      return;
    }

    final old = _controller;
    _controller = VideoPlayerController.asset(asset);

    try {
      await _controller!.initialize();
      _controller!
        ..setLooping(true)
        ..setVolume(0.0);
      if (autoplay) {
        _controller!.play();
      }
      if (mounted) {
        setState(() {
          _currentAsset = asset;
          _mood = mood;
        });
      }
      Future.delayed(const Duration(milliseconds: 50), () {
        try {
          old?.pause();
          old?.dispose();
        } catch (_) {}
      });
    } catch (e) {
      try {
        _controller?.dispose();
      } catch (_) {}
      _controller = null;
      if (mounted) {
        setState(() {
          _currentAsset = null;
        });
      }
    }
  }

  Future<void> changeMood(Mood mood) async {
    if (!mounted) return;
    await _initForMood(mood, autoplay: true);
  }

  @override
  void dispose() {
    try {
      _controller?.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    
    // Removed outer container decoration to make avatar "float"
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: Colors.transparent, 
        child: ClipOval(
          child: AnimatedSwitcher(
            duration: widget.crossFadeDuration,
            switchInCurve: Curves.easeIn,
            switchOutCurve: Curves.easeOut,
            child: (_controller != null && _controller!.value.isInitialized)
                ? SizedBox(
                    key: ValueKey<String>(_currentAsset ?? 'video'),
                    width: size,
                    height: size,
                    child: FittedBox(
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      child: SizedBox(
                        width: _controller!.value.size.width,
                        height: _controller!.value.size.height,
                        child: VideoPlayer(_controller!),
                      ),
                    ),
                  )
                : Container(
                    key: const ValueKey<String>('placeholder'),
                    color: Colors.transparent,
                    child: Center(child: Icon(Icons.person, size: size * 0.5, color: Colors.white24)),
                  ),
          ),
        ),
      ),
    );
  }
}

/// --------- App root: background + Welcome ---------
class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> with TickerProviderStateMixin {
  late AnimationController _bgZoomController;
  late Animation<double> _bgZoom;
  Uint8List? avatarBytes;

  @override
  void initState() {
    super.initState();
    _bgZoomController = AnimationController(vsync: this, duration: const Duration(seconds: 120))..repeat(reverse: true);
    _bgZoom = Tween<double>(begin: 1.0, end: 1.08).animate(CurvedAnimation(parent: _bgZoomController, curve: Curves.linear));
  }

  @override
  void dispose() {
    _bgZoomController.dispose();
    super.dispose();
  }

  void setAvatar(Uint8List? bytes) => setState(() => avatarBytes = bytes);

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Galaxy background (network)
        AnimatedBuilder(
          animation: _bgZoom,
          builder: (_, child) => Transform.scale(scale: _bgZoom.value, child: child),
          child: Container(
            decoration: const BoxDecoration(
              image: DecorationImage(
                image: NetworkImage('https://images.unsplash.com/photo-1534796636912-3b95b3ab5986?q=80&w=2048&auto=format&fit=crop'), // Newer deep purple galaxy
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
        // radial overlay - purplish tint
        Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.2),
              radius: 1.3,
              colors: [Colors.deepPurple.withOpacity(0.3), Colors.black.withOpacity(0.8)],
              stops: const [0.0, 0.85],
            ),
          ),
        ),
        WelcomeToChat(avatarBytes: avatarBytes, onAvatarPicked: setAvatar),
      ],
    );
  }
}

/// --------- Welcome Screen ---------
class WelcomeToChat extends StatefulWidget {
  final Uint8List? avatarBytes;
  final ValueChanged<Uint8List?> onAvatarPicked;

  const WelcomeToChat({required this.avatarBytes, required this.onAvatarPicked, super.key});

  @override
  State<WelcomeToChat> createState() => _WelcomeToChatState();
}

class _WelcomeToChatState extends State<WelcomeToChat> with TickerProviderStateMixin {
  bool _started = false;
  bool _showUploadHint = false;
  late AnimationController _floatController;
  late Animation<double> _floatAnim;
  late AnimationController _fadeController;

  final GlobalKey<_MoodVideoAvatarState> _welcomeVideoKey = GlobalKey<_MoodVideoAvatarState>();

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat(reverse: true);
    _floatAnim = Tween<double>(begin: 0, end: -12).animate(CurvedAnimation(parent: _floatController, curve: Curves.easeInOut));
    _fadeController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _welcomeVideoKey.currentState?.changeMood(Mood.calm);
    });
  }

  @override
  void dispose() {
    _floatController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  Future<void> pickAvatar() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      if (res != null && res.files.isNotEmpty && res.files.first.bytes != null) {
        widget.onAvatarPicked(res.files.first.bytes);
        setState(() => _showUploadHint = false);
      }
    } catch (_) {}
  }

  Future<void> _onStart() async {
    // TTS greeting - Using "hi-IN" for Indian accent but deep pitch for Male tone
    final tts = FlutterTts();
    try {
      await tts.setLanguage('hi-IN');
      
      // Attempt to find the best Hindi voice
      var voices = await tts.getVoices;
      try {
        debugPrint("Available voices: $voices"); // Debug print
        List<dynamic> vList = voices as List<dynamic>;
        var targetVoice = vList.firstWhere(
            (v) {
              final s = v.toString().toLowerCase();
              return s.contains("google hindi") || (s.contains("hi-in") && s.contains("google"));
            },
            orElse: () => vList.firstWhere(
              (v) => v.toString().toLowerCase().contains("hi-in"),
              orElse: () => null
            )
        );
        
        if (targetVoice != null) {
          debugPrint("Selected Voice for Greetings: $targetVoice");
          await tts.setVoice({"name": targetVoice["name"], "locale": targetVoice["locale"]});
        }
      } catch (e) {
        debugPrint("Error setting specific voice: $e");
      }

      await tts.setSpeechRate(0.85); 
      await tts.setPitch(0.6); // Deeper pitch to simulate Indian Sage/Sadhu
      await tts.speak('Narayan Narayan! Pranam Guruji.');
    } catch (_) {}

    setState(() => _started = true);
    await _fadeController.forward();

    if (!mounted) return;

    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (_, __, ___) => ChatScreen(
        avatarBytes: widget.avatarBytes,
        onAvatarPick: pickAvatar,
        initialMood: Mood.calm,
      ),
      transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
    ));
  }

  Widget buildAvatar(double size) {
    if (widget.avatarBytes != null) {
      return GestureDetector(
        onTap: pickAvatar,
        child: AnimatedBuilder(
          animation: _floatAnim,
          builder: (_, child) => Transform.translate(offset: Offset(0, _floatAnim.value), child: child),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size / 2),
            ),
            child: ClipOval(child: Image.memory(widget.avatarBytes!, fit: BoxFit.cover)),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: pickAvatar,
      child: AnimatedBuilder(
        animation: _floatAnim,
        builder: (_, child) => Transform.translate(offset: Offset(0, _floatAnim.value), child: child),
        child: MoodVideoAvatar(key: _welcomeVideoKey, size: size),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = GoogleFonts.cinzelDecorative(
      fontSize: 32,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      shadows: [Shadow(blurRadius: 18, color: Colors.purple.shade900)],
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: Tween<double>(begin: 1, end: 0).animate(_fadeController),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              children: [
                const SizedBox(height: 36),
                buildAvatar(160),
                const SizedBox(height: 18),
                Text('Digital Jantar Mantar', style: titleStyle, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text('ASK THE COSMIC SAGE', style: TextStyle(color: Colors.cyan.shade200, letterSpacing: 2.0)),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _onStart,
                  style: ElevatedButton.styleFrom(
                    foregroundColor: Colors.black,
                    backgroundColor: Colors.transparent,
                    side: const BorderSide(color: Color(0xFFC04DFF), width: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                  ),
                  child: const Text('PRANAM GURUJI 🙏', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
                ),
                const SizedBox(height: 18),
                if (_showUploadHint) GestureDetector(onTap: pickAvatar, child: Text('(Image missing? Tap to upload)', style: TextStyle(color: Colors.purpleAccent.shade100))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// --------- Chat Screen ---------
class ChatMessage {
  final String text;
  final bool fromUser;
  ChatMessage({required this.text, required this.fromUser});
}

class ChatScreen extends StatefulWidget {
  final Uint8List? avatarBytes;
  final Future<void> Function() onAvatarPick;
  final Mood initialMood;

  const ChatScreen({
    required this.avatarBytes,
    required this.onAvatarPick,
    this.initialMood = Mood.calm,
    super.key
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final List<ChatMessage> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final FlutterTts _tts = FlutterTts();

  final GlobalKey<_MoodVideoAvatarState> _chatAvatarKey = GlobalKey<_MoodVideoAvatarState>();

  final Map<String, int> _questionCounts = {};

  bool _sending = false;
  bool _isFocused = false;
  bool _voiceInitialized = false;

  bool _isMuted = false;

  String _selectedLocale = 'hi-IN';
  String _selectedLanguageName = 'Hindi';

  final Map<String, String> _indianLanguages = {
    'hi-IN': 'Hindi',
    'en-IN': 'English (India)',
    'mr-IN': 'Marathi',
    'gu-IN': 'Gujarati',
    'ta-IN': 'Tamil',
    'te-IN': 'Telugu',
    'bn-IN': 'Bengali',
    'kn-IN': 'Kannada',
    'ml-IN': 'Malayalam',
  };

  void _toggleMute() {
    setState(() {
      _isMuted = !_isMuted;
    });
    if (_isMuted) {
      _tts.stop();
    }
  }

  /// Updated to valid model
  static const String GEMINI_API_KEY = "AIzaSyB_YODfL5DKzi1cXqjfBgmpUTNewmGMo14";
  static const String GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent";

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() { setState(() => _isFocused = _focusNode.hasFocus); });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _addBot("Narayan Narayan! 🙏 Boliye Prabhu, I am your cosmic guide.");
      _speak("Narayan Narayan! Boliye Prabhu, I am your cosmic guide.");
      _chatAvatarKey.currentState?.changeMood(widget.initialMood);
    });
  }

  Future<void> _initVoice() async {
    // Force re-init if language changed
    try {
      await _tts.setLanguage(_selectedLocale);
      
      var voices = await _tts.getVoices;
      try {
        List<dynamic> vList = voices as List<dynamic>;
        var targetVoice = vList.firstWhere(
            (v) {
              final s = v.toString().toLowerCase();
              return s.contains(_selectedLocale.toLowerCase());
            },
            orElse: () => null
        );
        
        if (targetVoice != null) {
          await _tts.setVoice({"name": targetVoice["name"], "locale": targetVoice["locale"]});
        }
      } catch (e) {
        debugPrint("Voice selection error: $e");
      }

      await _tts.setPitch(0.6); 
      await _tts.setSpeechRate(0.85);
      _voiceInitialized = true;
    } catch (_) {}
  }

  void _addUser(String text) {
    setState(() => _messages.add(ChatMessage(text: text, fromUser: true)));
    _scrollToBottom();
  }

  void _addBot(String text) {
    setState(() => _messages.add(ChatMessage(text: text, fromUser: false)));
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 80), () {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 150,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _speak(String text) async {
    if (_isMuted) return;
    await _initVoice();
    try {
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;

    final normalizedText = text.toLowerCase().trim();
    _questionCounts[normalizedText] = (_questionCounts[normalizedText] ?? 0) + 1;
    final bool isIrritated = (_questionCounts[normalizedText]! > 2);

    _controller.clear();
    _addUser(text);

    final loading = ChatMessage(text: "...consulting the stars...", fromUser: false);
    setState(() => _messages.add(loading));

    if (GEMINI_API_KEY.isEmpty) {
      setState(() {
        _messages.remove(loading);
        _messages.add(ChatMessage(text: "Narayan Narayan! Please insert your Gemini API key.", fromUser: false));
      });
      return;
    }

    _sending = true;

    try {
      final body = jsonEncode({
        "system_instruction": {
          "parts": [
            {"text": "You are Devrishi Narada Muni. Respond only about astronomy and Jantar Mantar. Start every answer with 'Narayan Narayan!'. Respond ONLY in $_selectedLanguageName language."}
          ]
        },
        "contents": [
          {
            "parts": [
              {"text": text}
            ]
          }
        ]
      });

      final res = await http.post(
        Uri.parse("$GEMINI_URL?key=$GEMINI_API_KEY"),
        headers: {"Content-Type": "application/json"},
        body: body,
      );

      _messages.remove(loading);

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final reply = data["candidates"]?[0]?["content"]?["parts"]?[0]?["text"] ?? "Narayan Narayan! I couldn't read the stars properly.";
        _addBot(reply);
        _speak(reply);

        if (isIrritated) {
          _chatAvatarKey.currentState?.changeMood(Mood.irritated);
        } else {
          final mood = MoodEngine.detectMoodFromText(reply);
          _chatAvatarKey.currentState?.changeMood(mood);
        }
      } else {
        _addBot("Narayan Narayan! Signal lost. (Error: ${res.statusCode})");
        _chatAvatarKey.currentState?.changeMood(Mood.irritated);
      }
    } catch (e) {
      _messages.remove(loading);
      _addBot("Narayan Narayan! Cosmic interference occurred. ($e)");
      _chatAvatarKey.currentState?.changeMood(Mood.irritated);
    }

    _sending = false;
  }

  Widget _messageBubble(ChatMessage msg) {
    final isUser = msg.fromUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          // Polished gradients
          gradient: isUser 
             ? const LinearGradient(colors: [Color(0xFF9C27B0), Color(0xFF673AB7)]) 
             : const LinearGradient(colors: [Color(0xFF424242), Color(0xFF303030)]),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : const Radius.circular(2),
            bottomRight: isUser ? const Radius.circular(2) : const Radius.circular(16),
          ),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4, offset: const Offset(1, 2))],
        ),
        child: Text(msg.text, style: const TextStyle(fontSize: 16, color: Colors.white, height: 1.4)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final avatar = widget.avatarBytes != null
        ? ClipOval(child: Image.memory(widget.avatarBytes!, width: 64, height: 64, fit: BoxFit.cover))
        : SizedBox(width: 64, height: 64, child: MoodVideoAvatar(key: _chatAvatarKey, size: 64, initialMood: widget.initialMood));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          // Glassmorphism Main Container
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                width: 760,
                margin: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2E003E).withOpacity(0.4), // More transparent
                  borderRadius: BorderRadius.circular(16),
                  // Border removed as requested
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.2),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Column(children: [
                            avatar,
                            const SizedBox(height: 6),
                            const Text("Devrishi Narada", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: 0.8)),
                            const SizedBox(height: 2),
                            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Container(width: 8, height: 8, decoration: BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.greenAccent.withOpacity(0.6), blurRadius: 6)])),
                              const SizedBox(width: 6),
                              const Text("Connected to Cosmos", style: TextStyle(color: Colors.white60, fontSize: 12)),
                            ]),
                          ]),
                          Positioned(
                            right: 16,
                            top: 16,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(_isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: Colors.white70),
                                  onPressed: _toggleMute,
                                  tooltip: _isMuted ? "Unmute Voice" : "Mute Voice",
                                ),
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.language, color: Colors.white70),
                                  tooltip: "Change Language",
                                  onSelected: (String locale) {
                                    setState(() {
                                      _selectedLocale = locale;
                                      _selectedLanguageName = _indianLanguages[locale]!;
                                      _voiceInitialized = false; // Force re-init voice
                                    });
                                  },
                                  itemBuilder: (BuildContext context) {
                                    return _indianLanguages.entries.map((entry) {
                                      return PopupMenuItem<String>(
                                        value: entry.key,
                                        child: Text(entry.value, style: const TextStyle(color: Colors.black)),
                                      );
                                    }).toList();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(20),
                        itemCount: _messages.length,
                        itemBuilder: (_, i) => _messageBubble(_messages[i]),
                      ),
                    ),
                    // Mood buttons removed for cleaner UI
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.1),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Row(children: [
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              focusNode: _focusNode,
                              decoration: const InputDecoration(
                                hintText: "Ask the sage...", 
                                hintStyle: TextStyle(color: Colors.white38), 
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(vertical: 12),
                              ),
                              style: const TextStyle(color: Colors.white),
                              onSubmitted: (_) => _send(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: _send,
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle, 
                                gradient: LinearGradient(
                                  colors: [Color(0xFFC04DFF), Color(0xFF7B1FA2)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                boxShadow: [BoxShadow(color: Colors.purpleAccent, blurRadius: 8, spreadRadius: -2)]
                              ),
                              child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                            ),
                          )
                        ]),
                      ),
                    )
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


}
