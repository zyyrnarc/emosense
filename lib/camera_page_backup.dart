
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:http/http.dart' as http;

class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  CameraController? _controller;

  // Status aplikasi
  bool _isLoading = true;
  bool _isDetecting = false;
  bool _isSaving = false;
  bool _isSaved = false;

  String? _errorMessage;
  String? _resultMessage;

  // Informasi sesi
  int _currentFrame = 0;
  int _totalFrames = 0;
  int _framesDetected = 0;
  int _totalDetections = 0;

  // Hasil deteksi YOLO
  Map<String, dynamic> _emotionCounts = {};
  Map<String, dynamic> _emotionProportions = {};

  // Alamat API Python FastAPI
  final String apiUrl =
      'http://127.0.0.1:8000/predict-session';

  final String saveApiUrl =
      'http://127.0.0.1:8000/save-respondent';

  // Pengaturan pengambilan gambar
  final int sessionFrames = 10;
  final int intervalSeconds = 2;

  // Terjemahan sembilan ekspresi
  final Map<String, String> emotionTranslations = {
    'Angry': 'Marah',
    'Contempt': 'Meremehkan',
    'Disgust': 'Jijik',
    'Fear': 'Takut',
    'Happy': 'Senang',
    'Natural': 'Netral',
    'Sad': 'Sedih',
    'Sleepy': 'Mengantuk',
    'Surprised': 'Terkejut',
  };

  // Emoji sembilan ekspresi
  final Map<String, String> emotionEmojis = {
    'Angry': '😠',
    'Contempt': '😏',
    'Disgust': '🤢',
    'Fear': '😨',
    'Happy': '😄',
    'Natural': '😐',
    'Sad': '😢',
    'Sleepy': '😴',
    'Surprised': '😲',
  };

  // Daftar 32 genre drama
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

  // Genre pilihan responden
  String? selectedGenre;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  // =====================================
  // 1. MENGAKTIFKAN KAMERA
  // =====================================

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();

      if (cameras.isEmpty) {
        throw Exception('Kamera tidak ditemukan.');
      }

      final camera = cameras.firstWhere(
        (camera) =>
            camera.lensDirection ==
            CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        camera,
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
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  // =====================================
  // 2. DETEKSI EKSPRESI MENGGUNAKAN YOLO
  // =====================================

  Future<void> _detectExpression() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _isDetecting ||
        _isSaving) {
      return;
    }

    setState(() {
      _isDetecting = true;
      _isSaved = false;
      _resultMessage = null;
      _currentFrame = 0;

      _emotionCounts = {};
      _emotionProportions = {};

      _totalFrames = 0;
      _framesDetected = 0;
      _totalDetections = 0;

      selectedGenre = null;
    });

    final List<XFile> photos = [];

    try {
      // Mengambil 10 foto
      for (int i = 0; i < sessionFrames; i++) {
        await Future.delayed(
          Duration(seconds: intervalSeconds),
        );

        if (!mounted) return;

        final photo = await _controller!.takePicture();

        photos.add(photo);

        setState(() {
          _currentFrame = i + 1;
        });
      }

      if (!mounted) return;

      setState(() {
        _resultMessage = 'Mengirim gambar ke AI...';
      });

      // Mengirim gambar ke Python API
      final request = http.MultipartRequest(
        'POST',
        Uri.parse(apiUrl),
      );

      for (int i = 0; i < photos.length; i++) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'files',
            await photos[i].readAsBytes(),
            filename: 'frame_${i + 1}.jpg',
          ),
        );
      }

      final streamedResponse = await request.send();

      final response = await http.Response.fromStream(
        streamedResponse,
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Server memberikan kode ${response.statusCode}: '
          '${response.body}',
        );
      }

      final data = jsonDecode(response.body);

      if (data['status'] != 'success') {
        throw Exception('API gagal memproses gambar.');
      }

      if (!mounted) return;

      setState(() {
        _totalFrames = data['total_frames'] ?? 0;

        _framesDetected =
            data['frames_with_detection'] ?? 0;

        _totalDetections =
            data['total_detections'] ?? 0;

        _emotionCounts = Map<String, dynamic>.from(
          data['emotion_counts'] ?? {},
        );

        _emotionProportions = Map<String, dynamic>.from(
          data['emotion_proportions'] ?? {},
        );

        _resultMessage = _totalDetections > 0
            ? 'Sesi deteksi berhasil!'
            : 'Belum ada ekspresi yang terdeteksi.';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _resultMessage = 'Gagal melakukan deteksi: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isDetecting = false;
        });
      }
    }
  }

  // =====================================
  // 3. MENYIMPAN DATA RESPONDEN KE API
  // =====================================

  Future<void> _saveRespondent() async {
    if (selectedGenre == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Silakan pilih genre favorit terlebih dahulu.',
          ),
        ),
      );
      return;
    }

    if (_totalDetections == 0 ||
        _emotionProportions.isEmpty) {
      return;
    }

    if (_isSaving || _isSaved) return;

    setState(() {
      _isSaving = true;
    });

    try {
      // Menyiapkan sembilan fitur ekspresi
      final Map<String, dynamic> payload = {
        'angry': _emotionProportions['Angry'] ?? 0.0,
        'contempt': _emotionProportions['Contempt'] ?? 0.0,
        'disgust': _emotionProportions['Disgust'] ?? 0.0,
        'fear': _emotionProportions['Fear'] ?? 0.0,
        'happy': _emotionProportions['Happy'] ?? 0.0,
        'natural': _emotionProportions['Natural'] ?? 0.0,
        'sad': _emotionProportions['Sad'] ?? 0.0,
        'sleepy': _emotionProportions['Sleepy'] ?? 0.0,
        'surprised': _emotionProportions['Surprised'] ?? 0.0,
        'preferred_genre': selectedGenre,
      };

      // Mengirim data ke FastAPI
      final response = await http.post(
        Uri.parse(saveApiUrl),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode(payload),
      );

      final responseData = jsonDecode(response.body);

      if (response.statusCode == 200 &&
          responseData['status'] == 'success') {
        if (!mounted) return;

        setState(() {
          _isSaved = true;
          _resultMessage =
              'Data penelitian berhasil disimpan!';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Berhasil! Data responden sudah masuk ke CSV.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        throw Exception(
          responseData['message'] ?? response.body,
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan data: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // =====================================
  // 4. TAMPILAN HASIL SEMBILAN EKSPRESI
  // =====================================

  Widget _buildEmotionResults() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            const Text(
              'Hasil Deteksi Ekspresi Wajah',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Persentase menunjukkan proporsi hasil deteksi '
              'YOLO selama sesi, bukan kepastian emosi.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),

            const SizedBox(height: 12),

            ...emotionTranslations.entries.map((entry) {
              final proportion =
                  (_emotionProportions[entry.key] as num?)
                      ?.toDouble() ??
                  0.0;

              final percentage = proportion * 100;

              final count =
                  _emotionCounts[entry.key] ?? 0;

              return Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 7,
                ),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          emotionEmojis[entry.key] ?? '🙂',
                          style: const TextStyle(
                            fontSize: 25,
                          ),
                        ),

                        const SizedBox(width: 8),

                        Expanded(
                          child: Text(
                            entry.value,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 15,
                            ),
                          ),
                        ),

                        Text(
                          '${percentage.toStringAsFixed(2)}% '
                          '($count)',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    LinearProgressIndicator(
                      value: proportion.clamp(0.0, 1.0),
                      minHeight: 8,
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // =====================================
  // 5. PILIHAN GENRE DRAMA FAVORIT
  // =====================================

  Widget _buildGenreSelection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            const Text(
              'Pilih Genre Drama Favorit',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),

            const SizedBox(height: 8),

            const Text(
              'Pilih satu genre drama yang paling kamu sukai. '
              'Jawaban ini digunakan untuk keperluan penelitian.',
            ),

            const SizedBox(height: 12),

            ...genres.map((genre) {
              return RadioListTile<String>(
                contentPadding: EdgeInsets.zero,
                dense: true,

                title: Text(genre['label']!),

                subtitle: Text(
                  genre['name']!,
                  style: const TextStyle(
                    fontSize: 12,
                  ),
                ),

                value: genre['name']!,

                groupValue: selectedGenre,

                onChanged: _isSaving || _isSaved
                    ? null
                    : (value) {
                        setState(() {
                          selectedGenre = value;
                        });
                      },
              );
            }),

            const SizedBox(height: 12),

            if (selectedGenre != null)
              Text(
                'Genre yang dipilih: $selectedGenre',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),

            const SizedBox(height: 16),

            // Tombol menyimpan hasil penelitian
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: selectedGenre == null ||
                        _isSaving ||
                        _isSaved
                    ? null
                    : _saveRespondent,

                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                    : Icon(
                        _isSaved
                            ? Icons.check_circle
                            : Icons.cloud_upload,
                      ),

                label: Text(
                  _isSaving
                      ? 'Menyimpan Data...'
                      : _isSaved
                          ? 'Data Berhasil Disimpan'
                          : 'Kirim Hasil Penelitian',
                ),
              ),
            ),

            if (_isSaved) ...[
              const SizedBox(height: 10),

              const Center(
                child: Text(
                  'Terima kasih telah berpartisipasi!',
                  style: TextStyle(
                    color: Colors.green,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // =====================================
  // 6. MENUTUP KAMERA
  // =====================================

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // =====================================
  // 7. TAMPILAN UTAMA APLIKASI
  // =====================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deteksi Ekspresi Wajah'),
      ),

      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )

          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Gagal membuka kamera:\n$_errorMessage',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )

              : _controller != null &&
                      _controller!.value.isInitialized
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),

                      child: Column(
                        children: [
                          // Preview kamera
                          AspectRatio(
                            aspectRatio:
                                _controller!.value.aspectRatio,

                            child: ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(16),

                              child: CameraPreview(
                                _controller!,
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Tombol memulai deteksi
                          SizedBox(
                            width: double.infinity,

                            child: ElevatedButton.icon(
                              onPressed: _isDetecting ||
                                      _isSaving
                                  ? null
                                  : _detectExpression,

                              icon: _isDetecting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child:
                                          CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.camera_alt,
                                    ),

                              label: Text(
                                _isDetecting
                                    ? 'Mengambil gambar '
                                        '$_currentFrame/$sessionFrames'
                                    : 'Mulai Sesi Deteksi (20 Detik)',
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          if (_isDetecting)
                            const Text(
                              'Silakan tunjukkan ekspresi wajah '
                              'secara alami selama sesi berlangsung.',
                              textAlign: TextAlign.center,
                            ),

                          // Pesan hasil
                          if (_resultMessage != null) ...[
                            const SizedBox(height: 16),

                            Text(
                              _resultMessage!,
                              textAlign: TextAlign.center,

                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                          ],

                          // Ringkasan sesi
                          if (!_isDetecting &&
                              _totalFrames > 0) ...[
                            const SizedBox(height: 16),

                            Card(
                              child: Padding(
                                padding:
                                    const EdgeInsets.all(16),

                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,

                                  children: [
                                    const Text(
                                      'Ringkasan Sesi',

                                      style: TextStyle(
                                        fontWeight:
                                            FontWeight.bold,
                                        fontSize: 18,
                                      ),
                                    ),

                                    const SizedBox(height: 12),

                                    Text(
                                      'Total gambar: $_totalFrames',
                                    ),

                                    Text(
                                      'Frame terdeteksi: '
                                      '$_framesDetected',
                                    ),

                                    Text(
                                      'Total deteksi wajah: '
                                      '$_totalDetections',
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            if (_totalDetections > 0) ...[
                              const SizedBox(height: 12),

                              _buildEmotionResults(),

                              const SizedBox(height: 12),

                              _buildGenreSelection(),
                            ],
                          ],
                        ],
                      ),
                    )

                  : const Center(
                      child: Text(
                        'Kamera belum tersedia',
                      ),
                    ),
    );
  }
}
