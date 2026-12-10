import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraController? _controller;

  bool _isLoading = false;
  bool _isDetecting = false;
  bool _isSaving = false;
  bool _isSaved = false;
  bool _hasConsent = false;

  String _errorMessage = '';
  String _resultMessage = '';

  int _currentFrame = 0;
  int _totalFrames = 0;
  int _framesDetected = 0;
  int _totalDetections = 0;

  Map<String, dynamic> _emotionCounts = {};
  Map<String, dynamic> _emotionProportions = {};

  String? selectedGenre;

  // Alamat API AI EmoSense.
  // Karena Flutter dan API berjalan di laptop yang sama,
  // alamat localhost ini dapat digunakan saat menjalankan Chrome.
  final String apiUrl = 'http://127.0.0.1:8000/predict-session';
  final String saveApiUrl = 'http://127.0.0.1:8000/save-respondent';

  final int sessionFrames = 10;
  final int intervalSeconds = 2;

  final Map<String, String> emotionTranslations = {
    'angry': 'Marah',
    'contempt': 'Meremehkan',
    'disgust': 'Jijik',
    'fear': 'Takut',
    'happy': 'Senang',
    'natural': 'Netral',
    'sad': 'Sedih',
    'sleepy': 'Mengantuk',
    'surprised': 'Terkejut',
  };

  final Map<String, String> emotionEmojis = {
    'angry': '😠',
    'contempt': '😏',
    'disgust': '🤢',
    'fear': '😨',
    'happy': '😄',
    'natural': '😐',
    'sad': '😢',
    'sleepy': '😴',
    'surprised': '😲',
  };

  final List<Map<String, String>> genres = [
    {'name': 'Action', 'label': 'Aksi'},
    {'name': 'Adventure', 'label': 'Petualangan'},
    {'name': 'Business', 'label': 'Bisnis'},
    {'name': 'Comedy', 'label': 'Komedi'},
    {'name': 'Crime', 'label': 'Kriminal'},
    {'name': 'Documentary', 'label': 'Dokumenter'},
    {'name': 'Drama', 'label': 'Drama'},
    {'name': 'Family', 'label': 'Keluarga'},
    {'name': 'Fantasy', 'label': 'Fantasi'},
    {'name': 'Food', 'label': 'Kuliner'},
    {'name': 'Historical', 'label': 'Sejarah'},
    {'name': 'Horror', 'label': 'Horor'},
    {'name': 'Law', 'label': 'Hukum'},
    {'name': 'Life', 'label': 'Kehidupan'},
    {'name': 'Martial Arts', 'label': 'Bela Diri'},
    {'name': 'Mature', 'label': 'Dewasa'},
    {'name': 'Medical', 'label': 'Medis'},
    {'name': 'Melodrama', 'label': 'Drama Emosional'},
    {'name': 'Military', 'label': 'Militer'},
    {'name': 'Music', 'label': 'Musik'},
    {'name': 'Mystery', 'label': 'Misteri'},
    {'name': 'Political', 'label': 'Politik'},
    {'name': 'Psychological', 'label': 'Psikologis'},
    {'name': 'Romance', 'label': 'Romantis'},
    {'name': 'Sci-Fi', 'label': 'Fiksi Ilmiah'},
    {'name': 'Sitcom', 'label': 'Komedi Situasi'},
    {'name': 'Sports', 'label': 'Olahraga'},
    {'name': 'Supernatural', 'label': 'Supranatural'},
    {'name': 'Thriller', 'label': 'Menegangkan'},
    {'name': 'Tokusatsu', 'label': 'Pahlawan Efek Khusus'},
    {'name': 'War', 'label': 'Perang'},
    {'name': 'Youth', 'label': 'Remaja'},
  ];

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _acceptConsent() async {
    setState(() {
      _hasConsent = true;
      _isLoading = true;
      _errorMessage = '';
    });

    await _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();

      if (cameras.isEmpty) {
        throw Exception('Kamera tidak ditemukan pada perangkat.');
      }

      CameraDescription selectedCamera = cameras.first;

      for (final camera in cameras) {
        if (camera.lensDirection == CameraLensDirection.front) {
          selectedCamera = camera;
          break;
        }
      }

      final controller = CameraController(
        selectedCamera,
        ResolutionPreset.medium,
        enableAudio: false,
      );

      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Gagal membuka kamera: $e';
      });
    }
  }

  Future<void> _detectExpression() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _isDetecting ||
        _isSaving) {
      return;
    }

    final List<XFile> photos = [];

    setState(() {
      _isDetecting = true;
      _currentFrame = 0;
      _totalFrames = 0;
      _framesDetected = 0;
      _totalDetections = 0;
      _emotionCounts = {};
      _emotionProportions = {};
      _resultMessage = '';
      _errorMessage = '';
      _isSaved = false;
      selectedGenre = null;
    });

    try {
      // Mengambil 10 gambar dari kamera.
      for (int i = 0; i < sessionFrames; i++) {
        if (!mounted) return;

        if (i > 0) {
          await Future.delayed(Duration(seconds: intervalSeconds));
        }

        if (!mounted) return;

        final photo = await _controller!.takePicture();
        photos.add(photo);

        if (!mounted) return;

        setState(() {
          _currentFrame = i + 1;
        });
      }

      // Mengirim gambar ke API AI EmoSense.
      final request = http.MultipartRequest('POST', Uri.parse(apiUrl));

      for (int i = 0; i < photos.length; i++) {
        final bytes = await photos[i].readAsBytes();

        request.files.add(
          http.MultipartFile.fromBytes(
            'files',
            bytes,
            filename: 'frame_${i + 1}.jpg',
          ),
        );
      }

      final streamedResponse = await request.send().timeout(
        const Duration(minutes: 3),
      );

      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode != 200) {
        throw Exception(
          'API gagal memproses gambar. '
          'Kode: ${response.statusCode}. '
          'Pesan: ${response.body}',
        );
      }

      final data = jsonDecode(response.body);

      if (data is! Map<String, dynamic>) {
        throw Exception('Format respons API tidak sesuai.');
      }

      // API terbaru mengirimkan "proportions",
      // bukan "emotion_proportions".
      if (data['proportions'] == null) {
        throw Exception('Data proportions tidak ditemukan pada respons API.');
      }

      final Map<String, dynamic> counts = Map<String, dynamic>.from(
        data['emotion_counts'] ?? {},
      );

      final Map<String, dynamic> proportions = Map<String, dynamic>.from(
        data['proportions'],
      );

      if (!mounted) return;

      setState(() {
        _totalFrames = data['total_frames'] ?? 0;
        _framesDetected = data['frames_with_detection'] ?? 0;
        _totalDetections = data['total_detections'] ?? 0;

        // Semua nama ekspresi menggunakan huruf kecil.
        _emotionCounts = counts;
        _emotionProportions = proportions;

        if (_totalDetections > 0) {
          _resultMessage =
              'Pengujian berhasil. Ekspresi wajah berhasil dianalisis.';
        } else {
          _resultMessage =
              'Wajah atau ekspresi belum terdeteksi. '
              'Silakan coba kembali.';
        }
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isDetecting = false;
        });
      }
    }

    // Tidak menggunakan dart:io atau File.delete(),
    // karena aplikasi ini dijalankan melalui Flutter Web.
    // File XFile dikelola oleh implementasi kamera/browser.
  }

  Future<void> _saveRespondent() async {
    if (selectedGenre == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih genre drama terlebih dahulu.'),
        ),
      );
      return;
    }

    if (_totalDetections <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada hasil deteksi ekspresi wajah.'),
        ),
      );
      return;
    }

    if (_isSaving || _isSaved) return;

    setState(() {
      _isSaving = true;
      _errorMessage = '';
    });

    try {
      // Mengirim sembilan fitur dengan nama lowercase
      // sesuai model dan API Python terbaru.
      final Map<String, dynamic> payload = {
        'angry': _emotionProportions['angry'] ?? 0.0,
        'contempt': _emotionProportions['contempt'] ?? 0.0,
        'disgust': _emotionProportions['disgust'] ?? 0.0,
        'fear': _emotionProportions['fear'] ?? 0.0,
        'happy': _emotionProportions['happy'] ?? 0.0,
        'natural': _emotionProportions['natural'] ?? 0.0,
        'sad': _emotionProportions['sad'] ?? 0.0,
        'sleepy': _emotionProportions['sleepy'] ?? 0.0,
        'surprised': _emotionProportions['surprised'] ?? 0.0,
        'preferred_genre': selectedGenre,
      };

      final response = await http
          .post(
            Uri.parse(saveApiUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 30));

      final responseData = jsonDecode(response.body);

      if (response.statusCode != 200) {
        throw Exception(
          responseData['detail'] ??
              responseData['message'] ??
              'Gagal menyimpan data responden.',
        );
      }

      // API terbaru mengirim respondent_id dan message,
      // bukan status: success.
      if (responseData['respondent_id'] == null) {
        throw Exception(
          responseData['message'] ?? 'Respons penyimpanan tidak sesuai.',
        );
      }

      if (!mounted) return;

      setState(() {
        _isSaved = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            responseData['message'] ??
                'Data berhasil disimpan ke database MySQL.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Gagal menyimpan data: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Widget _buildConsentPage() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 550),
          child: Card(
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.face_retouching_natural,
                    size: 70,
                    color: Colors.blue,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Persetujuan Pengujian EmoSense',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Aplikasi EmoSense menggunakan kamera untuk '
                    'menganalisis ekspresi wajah melalui sistem '
                    'kecerdasan buatan.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Ketentuan pengujian:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• Sistem mengambil 10 gambar wajah dengan '
                    'jeda sekitar 2 detik.\n'
                    '• Gambar dikirim ke API AI untuk dianalisis.\n'
                    '• Sistem mengenali 9 kategori ekspresi wajah.\n'
                    '• Hasil analisis ditampilkan pada aplikasi.\n'
                    '• Data responden hanya dikirim ke database '
                    'ketika pengguna memilih genre dan menekan '
                    'tombol penyimpanan.',
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _acceptConsent,
                      child: const Text('Saya Setuju dan Lanjutkan'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmotionResults() {
    if (_emotionProportions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hasil Analisis Ekspresi Wajah',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...emotionTranslations.entries.map((entry) {
              final String key = entry.key;

              final double proportion =
                  (_emotionProportions[key] as num?)?.toDouble() ?? 0.0;

              final int count = (_emotionCounts[key] as num?)?.toInt() ?? 0;

              final double percentage = proportion * 100;

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          emotionEmojis[key] ?? '',
                          style: const TextStyle(fontSize: 20),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.value,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text('${percentage.toStringAsFixed(1)}% ($count)'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: proportion.clamp(0.0, 1.0),
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ],
                ),
              );
            }),
            const Divider(),
            Text('Total gambar: $_totalFrames'),
            Text('Gambar dengan deteksi: $_framesDetected'),
            Text('Total deteksi: $_totalDetections'),
          ],
        ),
      ),
    );
  }

  Widget _buildGenreSelection() {
    if (_totalDetections <= 0) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pilih Genre Drama Favorit',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Pilih genre yang paling kamu sukai. '
              'Pilihan ini digunakan sebagai label preferensi genre.',
            ),
            const SizedBox(height: 12),
            RadioGroup<String>(
              groupValue: selectedGenre,
              onChanged: (value) {
                if (_isSaving || _isSaved) {
                  return;
                }
                setState(() {
                  selectedGenre = value;
                });
              },
              child: Column(
                children:
                    genres.map((genre) {
                      return RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(genre['label']!),
                        value: genre['name']!,
                      );
                    }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSaving || _isSaved ? null : _saveRespondent,
                icon:
                    _isSaving
                        ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.save),
                label: Text(
                  _isSaved
                      ? 'Data Berhasil Disimpan'
                      : _isSaving
                      ? 'Menyimpan Data...'
                      : 'Simpan Data Responden',
                ),
              ),
            ),
            if (_isSaved)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Data responden telah berhasil dikirim ke database.',
                  style: TextStyle(color: Colors.green),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraPage() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage.isNotEmpty && _controller == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.red, size: 50),
              const SizedBox(height: 12),
              Text(_errorMessage, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _initializeCamera,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (_controller == null || !_controller!.value.isInitialized) {
      return const Center(child: Text('Kamera belum siap.'));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Column(
            children: [
              const Text(
                'EmoSense - Deteksi Ekspresi Wajah',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),

              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  child: CameraPreview(_controller!),
                ),
              ),

              const SizedBox(height: 16),

              if (_isDetecting) ...[
                LinearProgressIndicator(
                  value: sessionFrames == 0 ? 0 : _currentFrame / sessionFrames,
                ),
                const SizedBox(height: 8),
                Text('Mengambil gambar $_currentFrame dari $sessionFrames'),
                const SizedBox(height: 12),
              ],

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed:
                      _isDetecting || _isSaving ? null : _detectExpression,
                  icon: const Icon(Icons.face),
                  label: Text(
                    _isDetecting
                        ? 'Sedang Menganalisis...'
                        : 'Mulai Pengujian Ekspresi',
                  ),
                ),
              ),

              if (_resultMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _resultMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color:
                          _totalDetections > 0 ? Colors.green : Colors.orange,
                    ),
                  ),
                ),

              if (_errorMessage.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _errorMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),

              _buildEmotionResults(),
              _buildGenreSelection(),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('EmoSense'), centerTitle: true),
      body: !_hasConsent ? _buildConsentPage() : _buildCameraPage(),
    );
  }
}
