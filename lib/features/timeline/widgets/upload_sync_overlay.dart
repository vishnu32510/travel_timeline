import 'package:flutter/material.dart';

import '../../../core/config/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';

/// Single-screen hero upload & sync overlay inspired by Plushify's clean launch UX.
/// Floats directly over the live Editorial Atlas world map.
class UploadSyncOverlay extends StatelessWidget {
  final TimelineState state;
  final AtlasPalette palette;
  final VoidCallback onPickFile;
  final VoidCallback onLoadDemo;
  final VoidCallback onShowExportGuide;

  const UploadSyncOverlay({
    super.key,
    required this.state,
    required this.palette,
    required this.onPickFile,
    required this.onLoadDemo,
    required this.onShowExportGuide,
  });

  @override
  Widget build(BuildContext context) {
    final isSyncing = state.status == TimelineLoadStatus.syncing;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            palette.chromeBg.withValues(alpha: 0.82),
            palette.chromeBg.withValues(alpha: 0.60),
            palette.chromeBg.withValues(alpha: 0.90),
          ],
        ),
      ),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: palette.chromeBg.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: palette.accentGold.withValues(alpha: 0.25),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: isSyncing
                    ? _buildSyncingBody()
                    : _buildUploadBody(context),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSyncingBody() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        SizedBox(
          width: 56,
          height: 56,
          child: CircularProgressIndicator(
            strokeWidth: 3.5,
            valueColor: AlwaysStoppedAnimation(palette.accentGold),
            backgroundColor: palette.progressTrack,
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'Syncing Your Journey',
          style: TextStyle(
            color: palette.chromeTextPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          state.syncMessage.isNotEmpty
              ? state.syncMessage
              : 'Analyzing coordinates & unlocking territories…',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.chromeTextSecondary,
            fontSize: 14,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 14),
        _PrivacyBadge(palette: palette),
      ],
    );
  }

  Widget _buildUploadBody(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Brand badge (RoamLine app emblem)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: palette.accentGold.withValues(alpha: 0.55),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16.5),
                child: Image.asset(
                  'assets/icon/app_icon.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.explore_rounded,
                    color: palette.accentGold,
                    size: 30,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          AppConstants.appName,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.chromeTextPrimary,
            fontSize: 30,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Google Maps Timeline Visualizer',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.accentGold,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Drop your Google Maps Timeline export to animate your flights, drives, and rides while unlocking every state & country you’ve conquered.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.chromeTextSecondary,
            fontSize: 14,
            height: 1.45,
          ),
        ),

        if (state.status == TimelineLoadStatus.error &&
            state.errorMessage != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: palette.coralFlight.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: palette.coralFlight.withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              state.errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.coralFlight,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],

        const SizedBox(height: 22),

        // Primary CTA: Upload & Sync Timeline JSON
        FilledButton.icon(
          onPressed: state.geoReady ? onPickFile : null,
          icon: const Icon(Icons.upload_file_rounded, size: 20),
          label: const Text('Upload Timeline JSON / ZIP'),
          style: FilledButton.styleFrom(
            backgroundColor: palette.accentGold,
            foregroundColor: palette.chromeBg,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Secondary CTA: Instant Demo Preview
        OutlinedButton.icon(
          onPressed: state.geoReady ? onLoadDemo : null,
          icon: Icon(
            Icons.play_circle_outline_rounded,
            size: 20,
            color: palette.chromeTextPrimary,
          ),
          label: Text(
            'Try 2026 Demo Journey',
            style: TextStyle(
              color: palette.chromeTextPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 15),
            side: BorderSide(
              color: Colors.white.withValues(alpha: 0.2),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),

        const SizedBox(height: 14),

        // Export instructions link
        TextButton.icon(
          onPressed: onShowExportGuide,
          icon: Icon(
            Icons.help_outline_rounded,
            size: 16,
            color: palette.chromeTextSecondary,
          ),
          label: Text(
            'How to export from Google Maps (iOS & Android)',
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: 6),
        _PrivacyBadge(palette: palette),
      ],
    );
  }
}

class _PrivacyBadge extends StatelessWidget {
  final AtlasPalette palette;

  const _PrivacyBadge({required this.palette});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.verified_user_outlined,
          size: 14,
          color: palette.trainTint,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '100% On-Device · Offline · Zero Data Uploaded',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Modal bottom sheet showing an animated walkthrough GIF + quick steps
/// to export Timeline.json on iOS & Android.
class ExportGuideSheet extends StatelessWidget {
  final AtlasPalette palette;

  const ExportGuideSheet({super.key, required this.palette});

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    return Container(
      constraints: BoxConstraints(maxHeight: maxH),
      decoration: BoxDecoration(
        color: palette.chromeBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: palette.accentGold.withValues(alpha: 0.25)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.progressTrack,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'How to Export Google Maps Timeline',
                style: TextStyle(
                  color: palette.chromeTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Watch the 3-step walkthrough below, then pick your saved JSON file.',
                style: TextStyle(
                  color: palette.chromeTextSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 14),
              // Animated PII-free 3-step GIF walkthrough
              Center(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 390),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: palette.accentGold.withValues(alpha: 0.4),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18.5),
                    child: Image.asset(
                      'assets/images/export_guide_ios.gif',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _StepBlock(
                title: 'On iPhone (iOS Google Maps)',
                steps:
                    '1. Open Google Maps → Tap your profile photo (top right)\n'
                    '2. Scroll down and tap Settings\n'
                    '3. Tap Location & privacy\n'
                    '4. Tap Export Timeline data → Save JSON to Files',
                palette: palette,
              ),
              const SizedBox(height: 12),
              _StepBlock(
                title: 'On Android',
                steps:
                    '1. Open Phone Settings → Location → Location services\n'
                    '2. Tap Timeline → Export Timeline data\n'
                    '3. Save Timeline.json and upload it here',
                palette: palette,
              ),
              const SizedBox(height: 12),
              _StepBlock(
                title: 'Legacy Google Takeout',
                steps:
                    'Also supports Takeout .zip archives, Records.json, and Semantic Location History JSON files.',
                palette: palette,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepBlock extends StatelessWidget {
  final String title;
  final String steps;
  final AtlasPalette palette;

  const _StepBlock({
    required this.title,
    required this.steps,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.chromeSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: palette.accentGold,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            steps,
            style: TextStyle(
              color: palette.chromeTextPrimary.withValues(alpha: 0.9),
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
