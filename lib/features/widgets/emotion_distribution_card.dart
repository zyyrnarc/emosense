
import 'package:flutter/material.dart';
import 'package:emosense/core/theme/app_colors.dart';
import 'package:emosense/data/models/emotion_model.dart';

class EmotionDistributionCard extends StatelessWidget {
  final EmotionModel emotion;

  const EmotionDistributionCard({
    super.key,
    required this.emotion,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        children: [
          Row(
            children: [
              Text(emotion.emoji),
              const SizedBox(width: 7),
              Text(
                emotion.name,
                style: const TextStyle(fontSize: 12),
              ),
              const Spacer(),
              Text(
                '${emotion.percentage.toStringAsFixed(1)}%',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: emotion.percentage / 100,
              minHeight: 8,
              backgroundColor: AppColors.surfaceLow,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 3),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${emotion.total} deteksi',
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}