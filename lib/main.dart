import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF1a1a2e),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF4fc3f7),
          surface: Color(0xFF0d1b2a),
        ),
      ),
      home: const VoicePage(),
    );
  }
}

class VoicePage extends StatefulWidget {
  const VoicePage({super.key});

  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage>
    with SingleTickerProviderStateMixin {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _isListening = false;
  bool _speechAvailable = false;
  bool _isSpeaking = false;

  String _text = '';
  String _partialText = '';
  String _localeId = 'uz_UZ';
  int _wordCount = 0;
  final Stopwatch _stopwatch = Stopwatch();
  String _elapsedTime = '0:00';

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // --- FIX: partial matni finalga qo'shilganini track qilish uchun ---
  bool _hasFinalResult = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.18).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _initSpeech();
    _initTts();
  }

  Future<void> _initTts() async {
    await _tts.setLanguage('uz-UZ');
    await _tts.setSpeechRate(0.45);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);

    _tts.setStartHandler(() {
      if (mounted) setState(() => _isSpeaking = true);
    });
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _tts.setErrorHandler((msg) {
      if (mounted) setState(() => _isSpeaking = false);
    });
  }

  Future<void> _speak() async {
    if (_text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('O\'qiladigan matn yo\'q!'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_isSpeaking) {
      await _tts.stop();
      return;
    }

    // TTS tilini localeId ga qarab sozlash
    final ttsLang = switch (_localeId) {
      'uz_UZ' => 'uz-UZ',
      'ru_RU' => 'ru-RU',
      'en_US' => 'en-US',
      _ => 'uz-UZ',
    };
    await _tts.setLanguage(ttsLang);
    await _tts.speak(_text);
  }

  Future<void> _initSpeech() async {
    try {
      _speechAvailable = await _speech.initialize(
        onError: (error) {
          debugPrint('Speech error: ${error.errorMsg}');
          if (mounted) {
            setState(() => _isListening = false);
            _stopwatch.stop();
            _pulseController.stop();
          }
        },
        onStatus: (status) {
          debugPrint('Speech status: $status');
          // FIX: status callback'da _partialText qo'shmaymiz
          // faqat tinglashni to'xtatamiz
          if ((status == 'done' || status == 'notListening') && _isListening) {
            if (mounted) {
              setState(() {
                _isListening = false;
                // FIX: partial text faqat final result kelmagan bo'lsagina qo'shiladi
                // Agar haFinalResult = true bo'lsa, partial allaqachon final orqali qo'shilgan
                if (_partialText.isNotEmpty && !_hasFinalResult) {
                  _text += (_text.isEmpty ? '' : ' ') + _partialText;
                  _wordCount = _text
                      .split(RegExp(r'\s+'))
                      .where((w) => w.isNotEmpty)
                      .length;
                }
                _partialText = '';
                _hasFinalResult = false;
              });
              _stopwatch.stop();
              _pulseController.stop();
              _pulseController.reset();
            }
          }
        },
        debugLogging: true,
      );
    } catch (e) {
      debugPrint('Speech init error: $e');
      _speechAvailable = false;
    }
    if (mounted) setState(() {});
  }

  Future<void> _startListening() async {
    // Agar TTS o'qiyotgan bo'lsa, avval to'xtatamiz
    if (_isSpeaking) await _tts.stop();

    if (!_speechAvailable) {
      await _initSpeech();
    }

    if (!_speechAvailable) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Mikrofon ishlamayapti! Ruxsatni tekshiring.'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    if (_speech.isListening) await _speech.stop();

    setState(() {
      _isListening = true;
      _partialText = '';
      _hasFinalResult = false; // FIX: yangi tinglash boshlanishida reset
    });

    _stopwatch.start();
    _pulseController.repeat(reverse: true);
    _startTimer();

    await _speech.listen(
      localeId: _localeId,
      listenFor: const Duration(minutes: 5),
      pauseFor: const Duration(seconds: 5),
      onResult: (result) {
        if (!mounted) return;
        setState(() {
          if (result.finalResult) {
            // FIX: faqat final result kelganda matnga qo'shamiz
            // va _hasFinalResult = true qilamiz
            if (result.recognizedWords.isNotEmpty) {
              _text += (_text.isEmpty ? '' : ' ') + result.recognizedWords;
              _wordCount = _text
                  .split(RegExp(r'\s+'))
                  .where((w) => w.isNotEmpty)
                  .length;
              _hasFinalResult = true;
            }
            _partialText = '';
          } else {
            // Faqat ko'rsatish uchun — matnga qo'shmaymiz
            _partialText = result.recognizedWords;
            _hasFinalResult = false;
          }
        });
      },
      cancelOnError: false,
      partialResults: true,
      listenMode: stt.ListenMode.dictation,
    );
  }

  void _stopListening() {
    if (!_isListening) return;
    // FIX: bu yerda partial text qo'shmaymiz
    // onStatus callback 'done' kelganda o'zi hal qiladi
    _speech.stop();
    setState(() {
      _isListening = false;
      // FIX: stop bosilganda agar hali final kelmagan partial bo'lsa qo'shamiz
      if (_partialText.isNotEmpty && !_hasFinalResult) {
        _text += (_text.isEmpty ? '' : ' ') + _partialText;
        _wordCount = _text
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .length;
      }
      _partialText = '';
      _hasFinalResult = false;
    });
    _stopwatch.stop();
    _pulseController.stop();
    _pulseController.reset();
  }

  void _startTimer() {
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(() {
        final s = _stopwatch.elapsed.inSeconds;
        _elapsedTime = '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
      });
      return _isListening;
    });
  }

  void _clearText() {
    if (_isSpeaking) _tts.stop();
    setState(() {
      _text = '';
      _partialText = '';
      _wordCount = 0;
      _hasFinalResult = false;
      _stopwatch.reset();
      _elapsedTime = '0:00';
    });
  }

  void _copyText() {
    if (_text.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: _text));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Matn nusxalandi!'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  Widget _langButton(String label, String locale) {
    final isActive = _localeId == locale;
    return GestureDetector(
      onTap: () => setState(() => _localeId = locale),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFF0f3460) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive
                ? const Color(0xFF4fc3f7)
                : Colors.white.withOpacity(0.15),
            width: 0.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            color: isActive
                ? const Color(0xFF4fc3f7)
                : Colors.white.withOpacity(0.5),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Voice Recorder',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFccd6f6),
                    ),
                  ),
                  Row(
                    children: [
                      _langButton('UZ', 'uz_UZ'),
                      const SizedBox(width: 6),
                      _langButton('RU', 'ru_RU'),
                      const SizedBox(width: 6),
                      _langButton('EN', 'en_US'),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Text area
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0d1b2a),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isSpeaking
                          ? const Color(0xFF4fc3f7).withOpacity(0.6)
                          : const Color(0xFF1e3a5f),
                      width: _isSpeaking ? 1.0 : 0.5,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: _text,
                            style: const TextStyle(
                              fontSize: 16,
                              color: Color(0xFFccd6f6),
                              height: 1.7,
                            ),
                          ),
                          if (_partialText.isNotEmpty)
                            TextSpan(
                              text:
                              (_text.isNotEmpty ? ' ' : '') + _partialText,
                              style: TextStyle(
                                fontSize: 16,
                                color:
                                const Color(0xFF4fc3f7).withOpacity(0.6),
                                height: 1.7,
                              ),
                            ),
                          if (_text.isEmpty && _partialText.isEmpty)
                            TextSpan(
                              text:
                              'Mikrofon tugmasini bosib ushlab gapiring...',
                              style: TextStyle(
                                fontSize: 15,
                                color: Colors.white.withOpacity(0.25),
                                height: 1.7,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Stats & actions row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _statChip(Icons.text_fields, '$_wordCount so\'z'),
                  _statChip(Icons.timer_outlined, _elapsedTime),
                  _iconAction(Icons.copy_outlined, 'Nusxa', _copyText,
                      const Color(0xFF4fc3f7)),
                  _iconAction(Icons.delete_outline, "O'chirish", _clearText,
                      const Color(0xFFe57373)),
                ],
              ),

              const SizedBox(height: 20),

              // TTS O'qib berish tugmasi
              GestureDetector(
                onTap: _speak,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    color: _isSpeaking
                        ? const Color(0xFF4fc3f7).withOpacity(0.15)
                        : const Color(0xFF0f3460),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: _isSpeaking
                          ? const Color(0xFF4fc3f7)
                          : const Color(0xFF1e3a5f),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isSpeaking
                            ? Icons.stop_rounded
                            : Icons.volume_up_rounded,
                        size: 18,
                        color: const Color(0xFF4fc3f7),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isSpeaking ? 'To\'xtatish' : 'O\'qib berish',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF4fc3f7),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // Mic button
              GestureDetector(
                onLongPress: _startListening,
                onLongPressUp: _stopListening,
                child: ScaleTransition(
                  scale: _isListening
                      ? _pulseAnimation
                      : const AlwaysStoppedAnimation(1.0),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: _isListening ? 88 : 76,
                    height: _isListening ? 88 : 76,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: _isListening
                            ? [
                          const Color(0xFFef5350),
                          const Color(0xFFc62828),
                        ]
                            : [
                          const Color(0xFF1976d2),
                          const Color(0xFF0d47a1),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(50),
                      boxShadow: _isListening
                          ? [
                        BoxShadow(
                          color:
                          const Color(0xFFef5350).withOpacity(0.4),
                          blurRadius: 20,
                          spreadRadius: 4,
                        ),
                      ]
                          : [],
                    ),
                    child: const Icon(
                      Icons.mic,
                      size: 36,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              AnimatedOpacity(
                opacity: _isListening ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 300),
                child: const Text(
                  '● TINGLAYAPTI...',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFFef5350),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
              ),

              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0f3460),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: const Color(0xFF4fc3f7)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF4fc3f7),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _iconAction(
      IconData icon, String label, VoidCallback onTap, Color color) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}