import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/api_config.dart';

/// Alamat backend dapat diatur saat build dengan
/// `--dart-define=EMOSENSE_API_URL=http://192.168.1.10:8000`.
/// Default mengarah ke komputer backend di jaringan lokal saat ini.
///
/// Untuk http:// (non-HTTPS) di Android 9+, tambahkan di
/// `android/app/src/main/AndroidManifest.xml` pada tag `application`:
///   `android:usesCleartextTraffic="true"`
/// dan pastikan ada `<uses-permission android:name="android.permission.INTERNET"/>`
/// di luar tag `<application>`.
const String kBaseUrl = kApiBaseUrl;

Uri _emotionApiUri(String path) => apiUri(path);

class EmotionMeta {
  final String key, emoji, title, desc, bubble, label;
  final Color color;
  const EmotionMeta(
    this.key,
    this.emoji,
    this.title,
    this.desc,
    this.bubble,
    this.label,
    this.color,
  );
}

const Map<String, EmotionMeta> _metas = {
  'happy': EmotionMeta(
    'happy',
    '😊',
    'Bahagia / Senang',
    'Ekspresi riang dan bersemangat',
    'Senyum Terdeteksi!',
    'Senang',
    Color(0xFF6CF8BB),
  ),
  'neutral': EmotionMeta(
    'neutral',
    '😐',
    'Netral',
    'Ekspresi tenang dan datar',
    'Wajah Netral Terdeteksi',
    'Netral',
    Color(0xFFB4C5FF),
  ),
  'surprise': EmotionMeta(
    'surprise',
    '😲',
    'Terkejut',
    'Ekspresi kaget atau tak menduga',
    'Ekspresi Terkejut!',
    'Terkejut',
    Color(0xFFFFB95F),
  ),
  'sad': EmotionMeta(
    'sad',
    '😢',
    'Sedih',
    'Ekspresi murung atau kecewa',
    'Wajah Sedih Terdeteksi',
    'Sedih',
    Color(0xFF8FA8E8),
  ),
  'angry': EmotionMeta(
    'angry',
    '😠',
    'Marah',
    'Ekspresi kesal atau tegang',
    'Wajah Marah Terdeteksi',
    'Marah',
    Color(0xFFFF8A80),
  ),
  'fear': EmotionMeta(
    'fear',
    '😨',
    'Takut',
    'Ekspresi cemas atau khawatir',
    'Wajah Takut Terdeteksi',
    'Takut',
    Color(0xFFC4B5FD),
  ),
  'disgust': EmotionMeta(
    'disgust',
    '🤢',
    'Jijik',
    'Ekspresi tidak suka',
    'Wajah Jijik Terdeteksi',
    'Jijik',
    Color(0xFFA3D977),
  ),
  'contempt': EmotionMeta(
    'contempt',
    '😒',
    'Meremehkan',
    'Ekspresi meremehkan atau memandang rendah',
    'Ekspresi Meremehkan Terdeteksi',
    'Meremehkan',
    Color(0xFFD6A4E8),
  ),
  'sleepy': EmotionMeta(
    'sleepy',
    '😴',
    'Mengantuk',
    'Ekspresi lelah atau mengantuk',
    'Ekspresi Mengantuk Terdeteksi',
    'Mengantuk',
    Color(0xFF9DD7E8),
  ),
};

const Map<String, String> _alias = {
  'happiness': 'happy',
  'senang': 'happy',
  'bahagia': 'happy',
  'netral': 'neutral',
  'surprised': 'surprise',
  'terkejut': 'surprise',
  'sadness': 'sad',
  'sedih': 'sad',
  'anger': 'angry',
  'marah': 'angry',
  'fearful': 'fear',
  'takut': 'fear',
  'disgusted': 'disgust',
  'jijik': 'disgust',
  'merendahkan': 'contempt',
  'mengantuk': 'sleepy',
  'natural': 'neutral',
};

String normalizeEmotion(String raw) {
  final k = raw.trim().toLowerCase();
  if (_metas.containsKey(k)) return k;
  return _alias[k] ?? 'neutral';
}

EmotionMeta emotionMeta(String raw) => _metas[normalizeEmotion(raw)]!;
List<EmotionMeta> get allEmotions => _metas.values.toList();

class OtherEmotion {
  final String key;
  final double percent;
  const OtherEmotion(this.key, this.percent);
}

class DramaRecommendation {
  final String title;
  final String genres;
  final String synopsis;
  final double? score;
  final double? matchScore;
  final List<String> matchingGenres;

  const DramaRecommendation({
    required this.title,
    required this.genres,
    required this.synopsis,
    this.score,
    this.matchScore,
    this.matchingGenres = const [],
  });

  factory DramaRecommendation.fromJson(Map<String, dynamic> json) {
    return DramaRecommendation(
      title: json['title']?.toString() ?? 'Drama rekomendasi',
      genres: json['genres']?.toString() ?? '-',
      synopsis: json['synopsis']?.toString() ?? '',
      score: _toDouble(json['score']),
      matchScore: _toDouble(
        json['emotion_match_score'] ?? json['hybrid_score'],
      ),
      matchingGenres:
          (json['matching_genres'] as List?)
              ?.map((value) => value.toString())
              .toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'genres': genres,
    'synopsis': synopsis,
    'score': score,
    'emotion_match_score': matchScore,
    'matching_genres': matchingGenres,
  };
}

double? _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

class EmotionResult {
  final String key;
  final double confidence; // 0–100
  final List<OtherEmotion> others;
  final String? personName; // hasil pengenalan wajah (opsional)
  final bool corrected; // sudah dikoreksi manual oleh pengguna
  final DramaRecommendation? recommendation;

  const EmotionResult({
    required this.key,
    required this.confidence,
    this.others = const [],
    this.personName,
    this.corrected = false,
    this.recommendation,
  });

  /// Format JSON dari POST /api/v1/emotions/predict (multipart field `image`):
  /// {
  ///   "emotion": "happy",
  ///   "confidence": 96.8,                       // boleh 0–1 atau 0–100
  ///   "probabilities": {"happy":96.8,"neutral":2.1,"surprise":1.1},
  ///   "name": "Sinta Rahayu"                    // opsional
  /// }
  factory EmotionResult.fromJson(Map<String, dynamic> j) {
    final probs = <String, double>{};
    final raw = j['probabilities'] ?? j['scores'];
    if (raw is Map) {
      raw.forEach((k, v) {
        final d = _toDouble(v);
        if (d == null) return;
        final nk = normalizeEmotion('$k');
        // Jika beberapa alias menuju kunci yang sama, ambil yang terbesar.
        probs[nk] = math.max(probs[nk] ?? 0.0, d);
      });
    }

    String? top = (j['emotion'] ?? j['label'])?.toString();
    if (top == null && probs.isNotEmpty) {
      top = probs.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }
    final key = normalizeEmotion(top ?? 'neutral');

    var conf = _toDouble(j['confidence']) ?? probs[key] ?? 0.0;

    // Deteksi skala (0–1 atau 0–100) dari semua nilai yang ada.
    final maxVal = [conf, ...probs.values].reduce(math.max);
    final scale = maxVal <= 1.0 ? 100.0 : 1.0;
    double r1(double v) => double.parse((v * scale).toStringAsFixed(1));
    conf = r1(conf);

    final others =
        probs.entries
            .where((e) => e.key != key)
            .map((e) => OtherEmotion(e.key, r1(e.value)))
            .toList()
          ..sort((a, b) => b.percent.compareTo(a.percent));

    final name = (j['name'] ?? j['person'])?.toString().trim();
    final rawRecommendation = j['recommendation'];
    final recommendation =
        rawRecommendation is Map<String, dynamic>
            ? DramaRecommendation.fromJson(rawRecommendation)
            : null;

    return EmotionResult(
      key: key,
      confidence: conf,
      others: others.take(2).toList(),
      personName: (name == null || name.isEmpty) ? null : name,
      recommendation: recommendation,
    );
  }
}

// ───────────────────────── API ─────────────────────────
class EmotionApi {
  static const _timeout = Duration(seconds: 20);

  /// Mengembalikan null jika wajah tidak terdeteksi.
  /// Melempar TimeoutException / SocketException / HttpException / FormatException
  /// untuk kesalahan jaringan atau server — tangani di pemanggil.
  static Future<EmotionResult?> predict(
    Uint8List imageBytes, {
    String filename = 'capture.jpg',
  }) async {
    final res = await () async {
      final req = http.MultipartRequest(
          'POST',
          _emotionApiUri('api/v1/emotions/predict'),
        )
        ..files.add(
          http.MultipartFile.fromBytes('image', imageBytes, filename: filename),
        );
      final streamed = await req.send();
      return http.Response.fromStream(streamed);
    }().timeout(_timeout); // timeout mencakup seluruh request + respons

    if (res.statusCode != 200) {
      if (res.statusCode == 422) {
        try {
          final body = jsonDecode(utf8.decode(res.bodyBytes));
          final detail = body is Map ? body['detail']?.toString() : null;
          if (detail != null &&
              (detail.toLowerCase().contains('wajah') ||
                  detail.toLowerCase().contains('ekspresi'))) {
            return null;
          }
        } catch (_) {}
      }
      var message = 'Server ${res.statusCode}';
      try {
        final body = jsonDecode(utf8.decode(res.bodyBytes));
        if (body is Map && body['detail'] != null) {
          message = '$message: ${body['detail']}';
        }
      } catch (_) {}
      throw HttpException(message);
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    if (j is! Map<String, dynamic>) {
      throw const FormatException('Respons tidak valid');
    }
    if (j['face_detected'] == false) return null;
    return EmotionResult.fromJson(j);
  }

  /// Analisis foto manual sekaligus mengambil rekomendasi drama dari API.
  static Future<EmotionResult?> recommendByEmotion(
    Uint8List imageBytes, {
    String filename = 'capture.jpg',
  }) async {
    final request = http.MultipartRequest(
        'POST',
        _emotionApiUri('api/v1/recommendations/by-emotion'),
      )
      ..files.add(
        http.MultipartFile.fromBytes('image', imageBytes, filename: filename),
      );
    final streamed = await request.send().timeout(_timeout);
    final response = await http.Response.fromStream(streamed);
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));

    if (response.statusCode != 200) {
      final detail = decoded is Map ? decoded['detail']?.toString() : null;
      if (response.statusCode == 422 &&
          detail != null &&
          (detail.toLowerCase().contains('wajah') ||
              detail.toLowerCase().contains('ekspresi'))) {
        return null;
      }
      throw HttpException(
        'Server ${response.statusCode}${detail == null ? '' : ': $detail'}',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons rekomendasi tidak valid.');
    }

    final recommendation = decoded['recommendation'];
    if (recommendation is! Map<String, dynamic>) {
      throw const FormatException('Server tidak mengirim rekomendasi drama.');
    }

    final rawPercentages = decoded['emotion_percentages'];
    final percentages = <String, double>{};
    if (rawPercentages is Map) {
      rawPercentages.forEach((key, value) {
        final number = _toDouble(value);
        if (number != null) percentages['$key'] = number;
      });
    }

    if (percentages.isEmpty) {
      final detection = decoded['detection'];
      final detections = detection is Map ? detection['detections'] : null;
      if (detections is List) {
        for (final item in detections) {
          if (item is! Map) continue;
          final emotion = item['emotion']?.toString();
          final confidence = _toDouble(item['confidence']);
          if (emotion == null || confidence == null) continue;
          percentages[emotion] = (percentages[emotion] ?? 0) + confidence;
        }
        final total = percentages.values.fold<double>(0, (a, b) => a + b);
        if (total > 0) {
          percentages.updateAll((_, value) => value / total * 100);
        }
      }
    }
    if (percentages.isEmpty) {
      throw const FormatException('Server tidak mengirim hasil ekspresi.');
    }

    final dominant = percentages.entries.reduce(
      (a, b) => a.value >= b.value ? a : b,
    );
    return EmotionResult.fromJson({
      'emotion': dominant.key,
      'confidence': dominant.value,
      'probabilities': percentages,
      'recommendation': recommendation,
    });
  }

  /// Kirim umpan balik (best effort, gagal diabaikan).
  static Future<void> sendFeedback({
    required String predicted,
    required bool correct,
    String? corrected,
  }) async {
    try {
      await http
          .post(
            _emotionApiUri('api/v1/emotions/feedback'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'predicted': predicted,
              'correct': correct,
              if (corrected != null) 'corrected': corrected,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }
}

// ───────────────────────── Riwayat ─────────────────────────
class HistoryItem {
  final String id;
  String key;
  final double confidence;
  final String? name;
  final DateTime time;
  final String? imagePath;
  final String? imageBase64;
  final DramaRecommendation? recommendation;

  HistoryItem({
    required this.id,
    required this.key,
    required this.confidence,
    required this.time,
    this.name,
    this.imagePath,
    this.imageBase64,
    this.recommendation,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'key': key,
    'confidence': confidence,
    'name': name,
    'time': time.millisecondsSinceEpoch,
    'imagePath': imagePath,
    'imageBase64': imageBase64,
    'recommendation': recommendation?.toJson(),
  };

  factory HistoryItem.fromJson(Map<String, dynamic> j) {
    // Jika file gambar sudah tidak ada, tetap muat entrinya tanpa gambar.
    var path = j['imagePath'] as String?;
    if (kIsWeb || (path != null && !File(path).existsSync())) path = null;
    final rawRecommendation = j['recommendation'];

    return HistoryItem(
      id: j['id'] as String,
      key: normalizeEmotion(j['key'] as String),
      confidence: (j['confidence'] as num).toDouble(),
      name: j['name'] as String?,
      time: DateTime.fromMillisecondsSinceEpoch(j['time'] as int),
      imagePath: path,
      imageBase64: j['imageBase64'] as String?,
      recommendation:
          rawRecommendation is Map
              ? DramaRecommendation.fromJson(
                Map<String, dynamic>.from(rawRecommendation),
              )
              : null,
    );
  }
}

class HistoryStore extends ChangeNotifier {
  HistoryStore._();
  static final HistoryStore instance = HistoryStore._();

  static const _prefKey = 'scan_history_v1';
  static const _maxItems = 50;
  final List<HistoryItem> items = [];

  // Antrean agar penyimpanan beruntun tidak saling menimpa.
  Future<void> _saveQueue = Future.value();

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getString(_prefKey);
      if (s == null) return;

      final loaded = <HistoryItem>[];
      for (final e in (jsonDecode(s) as List)) {
        try {
          loaded.add(HistoryItem.fromJson(e as Map<String, dynamic>));
        } catch (_) {
          // lewati entri yang rusak, jangan gagalkan seluruh riwayat
        }
      }
      items
        ..clear()
        ..addAll(loaded);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() {
    _saveQueue = _saveQueue.then((_) async {
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString(
          _prefKey,
          jsonEncode(items.map((e) => e.toJson()).toList()),
        );
      } catch (_) {}
    });
    return _saveQueue;
  }

  Future<void> _deleteFile(String? path) async {
    if (kIsWeb || path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<HistoryItem> add(EmotionResult r, Uint8List imageBytes) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    String? saved;
    String? imageBase64;
    if (!kIsWeb) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        saved = '${dir.path}/scan_$id.jpg';
        await File(saved).writeAsBytes(imageBytes, flush: true);
      } catch (_) {
        saved = null;
      }
    } else {
      try {
        final codec = await ui.instantiateImageCodec(
          imageBytes,
          targetWidth: 240,
          targetHeight: 240,
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (data != null) {
              imageBase64 = base64Encode(data.buffer.asUint8List());
            }
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      } catch (_) {}
    }
    final item = HistoryItem(
      id: id,
      key: r.key,
      confidence: r.confidence,
      name: r.personName,
      time: DateTime.now(),
      imagePath: saved,
      imageBase64: imageBase64,
      recommendation: r.recommendation,
    );
    items.insert(0, item);
    final maxItems = kIsWeb ? 16 : _maxItems;
    if (items.length > maxItems) {
      await _deleteFile(items.removeLast().imagePath);
    }
    notifyListeners();
    await _save();
    return item;
  }

  Future<void> relabel(String id, String key) async {
    final i = items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    items[i].key = normalizeEmotion(key);
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    final i = items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    await _deleteFile(items.removeAt(i).imagePath);
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    final paths = items.map((e) => e.imagePath).toList();
    items.clear();
    notifyListeners();
    for (final p in paths) {
      await _deleteFile(p);
    }
    await _save();
  }
}

// ───────────────────────── Bagikan & stiker ─────────────────────────
class ShareHelper {
  /// Tangkap widget (dibungkus RepaintBoundary) menjadi PNG.
  static Future<File> captureBoundary(
    GlobalKey key, {
    double pixelRatio = 3,
  }) async {
    final b = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b == null) throw StateError('Tampilan belum siap');
    final img = await b.toImage(pixelRatio: pixelRatio);
    return _writePng(img, 'hasil');
  }

  /// Buat stiker emoji PNG transparan 512×512.
  static Future<File> emojiSticker(String emoji) async {
    const s = 512.0;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final tp = TextPainter(
      text: TextSpan(text: emoji, style: const TextStyle(fontSize: 380)),
      textDirection: TextDirection.ltr,
    )..layout();

    // Skalakan agar emoji tidak terpotong jika glyph lebih besar dari kanvas.
    final fit = math.min(1.0, math.min(s / tp.width, s / tp.height));
    canvas.translate(s / 2, s / 2);
    canvas.scale(fit);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    tp.dispose();

    final img = await rec.endRecording().toImage(s.toInt(), s.toInt());
    return _writePng(img, 'stiker');
  }

  static Future<File> _writePng(ui.Image img, String prefix) async {
    try {
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Gagal membuat gambar');
      final dir = await getTemporaryDirectory();
      final f = File(
        '${dir.path}/${prefix}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      return await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
    } finally {
      img.dispose();
    }
  }

  static Future<void> shareFile(File f, String text) async {
    await Share.shareXFiles([XFile(f.path)], text: text);
  }
}
